"""Integration tests use an isolated SQLite DB and the real HTTP router."""
import os
os.environ["DATABASE_BACKEND"] = "sqlite"

from copy import deepcopy
from datetime import timedelta
import json
from pathlib import Path
import tempfile
import unittest
import subprocess
import sys

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from database import Base, get_db
from sqlalchemy.orm.exc import StaleDataError
from models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumAttempt, CurriculumReview, CurriculumProgress
from routers.curriculum import router
from scripts.seed_curriculum import seed, SEED
from services.curriculum_service import now, normalize


class CurriculumTests(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
        @event.listens_for(self.engine, "connect")
        def foreign_keys(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
        Base.metadata.create_all(self.engine)
        self.sessions = sessionmaker(self.engine, autoflush=False)
        with self.sessions() as db:
            seed(db)
        app = FastAPI()
        app.include_router(router)
        def override():
            with self.sessions() as db:
                yield db
        app.dependency_overrides[get_db] = override
        self.client = TestClient(app)
        self.headers = {"X-Firebase-UID": "learner-a"}
        self.prefix = "/curriculum/units/n5-u001"
        self.serial = 0

    def tearDown(self):
        self.client.close()
        self.engine.dispose()

    def get(self, path, status=200, headers=None):
        response = self.client.get(self.prefix + path, headers=headers or self.headers)
        self.assertEqual(response.status_code, status, response.text)
        return response.json()

    def post(self, path, body=None, status=200):
        response = self.client.post(self.prefix + path, json=body, headers=self.headers)
        self.assertEqual(response.status_code, status, response.text)
        return response.json()

    def start(self):
        self.post("/prerequisites", {"kana_ready": True})
        self.post("/stages/flashcards/complete")

    def answer_body(self, exercise, wrong=False, hinted=False):
        self.serial += 1
        return {"request_id": f"request-{self.serial}", "exercise_id": exercise["exercise_id"],
                "answer": "間違い" if wrong else exercise["accepted_answers"][0], "hint_used": hinted, "response_ms": 1000}

    def private_questions(self, stage):
        with self.sessions() as db:
            return [deepcopy(e.content) for e in db.query(CurriculumExercise).filter_by(stage=stage).order_by(CurriculumExercise.id)]

    def pass_stage(self, stage):
        result = None
        for exercise in self.private_questions(stage):
            result = self.post("/answers", self.answer_body(exercise))
        return result

    def test_seed_idempotent_and_only_pilot(self):
        with self.sessions() as db:
            seed(db)
            self.assertEqual(db.query(CurriculumUnit).count(), 1)
            self.assertEqual(db.query(CurriculumItem).count(), 9)
            self.assertEqual(db.query(CurriculumExercise).count(), 12)
        unit = self.get("")
        self.assertEqual(len(unit["items"]), 9)
        self.assertNotIn("accepted_answers", json.dumps(unit))
        shadowing = self.get("/shadowing")
        self.assertEqual(len(shadowing["script"]), 3)
        self.assertIsNone(shadowing["audio_path"])
        self.assertEqual(self.client.get("/curriculum/units/n5-u002").status_code, 404)

    def test_full_flow_and_user_isolation(self):
        self.assertEqual(self.get("/progress")["next_action"]["action"], "complete_prerequisites")
        self.post("/stages/grammar_lesson/complete", status=409)
        self.start()
        questions = self.get("/stages/vocab_test/questions")
        self.assertEqual(len(questions["questions"]), 6)
        self.assertNotIn("accepted_answers", json.dumps(questions))
        self.assertNotIn("explanation_vi", json.dumps(questions))
        result = self.pass_stage("vocab_test")
        self.assertEqual(result["next_action"]["action"], "grammar_lesson")
        self.post("/stages/grammar_lesson/complete")
        self.assertEqual(self.pass_stage("grammar_test")["next_action"]["action"], "integration")
        self.assertEqual(self.pass_stage("integration")["next_action"]["action"], "shadowing_handoff")
        result = self.post("/stages/shadowing_handoff/complete")
        self.assertEqual(result["next_action"]["action"], "session_complete")
        self.assertEqual(result["next_action"]["long_term_mastery"], "not_yet_measured")
        self.assertEqual(len(self.get("/reviews")), 9)
        self.assertEqual(self.get("/mistakes"), [])
        other = self.get("/progress", headers={"X-Firebase-UID": "learner-b"})
        self.assertEqual(other["next_action"]["action"], "complete_prerequisites")
        self.assertEqual(self.get("/reviews", headers={"X-Firebase-UID": "learner-b"}), [])

    def test_mistakes_first_answers_retry_and_idempotency(self):
        self.start()
        questions = self.private_questions("vocab_test")
        first_body = self.answer_body(questions[0], wrong=True)
        first = self.post("/answers", first_body)
        self.assertFalse(first["correct"])
        self.assertEqual(self.post("/answers", first_body), first)
        changed = {**first_body, "answer": questions[0]["accepted_answers"][0]}
        self.post("/answers", changed, status=409)
        self.post("/answers", self.answer_body(questions[0]), status=409)
        for index, exercise in enumerate(questions[1:]):
            result = self.post("/answers", self.answer_body(exercise, wrong=index == 0))
        self.assertEqual(result["next_action"]["action"], "remediate")
        self.assertAlmostEqual(result["stage_result"]["first_attempt_accuracy"], 4 / 6)
        self.post("/stages/grammar_lesson/complete", status=409)
        self.post("/stages/vocab_test/retry")
        self.assertEqual(self.pass_stage("vocab_test")["next_action"]["action"], "grammar_lesson")
        mistakes = self.get("/mistakes")
        self.assertEqual(len(mistakes), 2)
        self.assertTrue(all(m["prompt"] and m["explanation_vi"] for m in mistakes))
        with self.sessions() as db:
            attempts = db.query(CurriculumAttempt).all()
            self.assertEqual(len(attempts), 12)
            self.assertEqual(sum(not a.correct for a in attempts), 2)
            self.assertEqual({a.round for a in attempts}, {1, 2})
            seed(db)  # exact reseed remains valid after attempts

    def test_due_review_is_graded_and_persisted(self):
        self.start()
        self.pass_stage("vocab_test")
        with self.sessions() as db:
            row = db.query(CurriculumReview).first()
            item_id = row.item_id
            row.due_at = now() - timedelta(seconds=1)
            db.commit()
        self.assertEqual(self.get("/progress")["next_action"]["action"], "review_due")
        self.post("/stages/grammar_lesson/complete", status=409)
        review = next(r for r in self.get("/reviews") if r["item_id"] == item_id)
        with self.sessions() as db:
            exercise = deepcopy(db.get(CurriculumExercise, review["question"]["exercise_id"]).content)
        body = self.answer_body(exercise)
        self.post("/reviews/answers", body)
        self.post("/reviews/answers", body)  # network retry does not advance interval twice
        with self.sessions() as db:
            row = db.query(CurriculumReview).filter_by(item_id=item_id).one()
            self.assertEqual(row.repetitions, 2)
            self.assertFalse(row.weak)
            self.assertGreater(row.due_at, now() + timedelta(days=2))
        self.assertEqual(self.get("/progress")["next_action"]["action"], "grammar_lesson")

    def test_invalid_payload_foreign_exercises_and_hints(self):
        self.assertEqual(self.client.get(self.prefix + "/progress").status_code, 422)
        self.start()
        self.post("/stages/vocab_test/complete", status=422)
        self.post("/answers", {"request_id": "bad", "exercise_id": "other-unit", "answer": "a"}, status=404)
        exercise = self.private_questions("vocab_test")[0]
        body = self.answer_body(exercise)
        self.post("/answers", {**body, "score": 100}, status=422)
        hinted = {**body, "hint_used": True}
        result = self.post("/answers", hinted)
        self.assertTrue(result["correct"])
        self.assertFalse(result["counts_for_score"])
        self.assertEqual(len(self.get("/mistakes")), 1)
        self.assertEqual(normalize(" ガクセイ。 "), "がくせい")
        self.assertNotEqual(normalize("わ"), normalize("は"))

    def test_seed_rejects_grading_changes_after_attempts(self):
        self.start()
        self.post("/answers", self.answer_body(self.private_questions("vocab_test")[0]))
        payload = json.loads(SEED.read_text(encoding="utf-8"))
        payload["exercises"][0]["accepted_answers"] = ["wrong changed answer"]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "changed.json"
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.sessions() as db:
                with self.assertRaisesRegex(ValueError, "version content"):
                    seed(db, path)

    def test_concurrent_progress_cannot_overwrite_newer_answers(self):
        self.start()
        with self.sessions() as first, self.sessions() as second:
            stale = second.query(CurriculumProgress).one()
            current = first.query(CurriculumProgress).one()
            current.state = {**current.state, "review_events": 1}
            first.commit()
            stale.state = {**stale.state, "review_events": 2}
            with self.assertRaises(StaleDataError):
                second.commit()
            second.rollback()

    def test_main_starts_without_model_api_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = {**os.environ, "GEMINI_API_KEY": "", "GEMINI_API_KEYS": "",
                   "DATABASE_BACKEND": "sqlite", "SQLITE_DATABASE": str(Path(tmp) / "app.db")}
            result = subprocess.run([sys.executable, "-c",
                "import main; assert '/curriculum/units' in main.app.openapi()['paths']; print('APP_OK')"],
                env=env, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("APP_OK", result.stdout)


if __name__ == "__main__":
    unittest.main()
