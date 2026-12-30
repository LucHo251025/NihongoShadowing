import unittest
from datetime import datetime
from unittest.mock import AsyncMock, patch

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from api.database import Base
from api.models.ai_usage import AiUsage
from api.models.shadowing_segment import ShadowingSegment
from api.routers import evaluation, pronunciation
from api.services import pronunciation as service
from api.services.firebase_auth import require_firebase_owner, require_learner
from api.services.youtube_check_marks import TextMark
from api.tests.memory_db import use_memory_db

SCHOOL = "学校へ行きます。"
WATER = "水をください。"


class PronunciationProfileTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(evaluation.router)
        app.include_router(pronunciation.router)
        self.person = "alice"
        for identity in (require_learner, require_firebase_owner):
            app.dependency_overrides[identity] = lambda: self.person
        engine = use_memory_db(app, self)
        AiUsage.__table__.drop(engine)
        Base.metadata.create_all(engine)
        with Session(engine) as db:
            db.add(ShadowingSegment(id=7, kanji_content=SCHOOL, translation_vi="Tôi đến trường."))
            db.commit()
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.enterContext(patch.object(evaluation, "_ai_generate_tip", AsyncMock(return_value="")))
        self.at(2026, 12, 30, 5)

    def at(self, *moment):
        patcher = patch.object(service, "_now", return_value=datetime(*moment))
        patcher.start()
        self.addCleanup(patcher.stop)

    def read(self, sentence, *wrong, accuracy=80, segment_id=None):
        marks = [TextMark(text=word, correct=False) for word in wrong]
        score = evaluation.SentenceScore(accuracy, 70, 60, sentence, marks)
        with patch.object(evaluation, "_score_sentence", AsyncMock(return_value=score)):
            return self.client.post("/evaluate/shadowing", data={
                "expected_text": sentence,
                **({"segment_id": segment_id} if segment_id is not None else {}),
            })

    def profile(self):
        return self.client.get("/pronunciation/profile").raise_for_status().json()

    def words(self):
        return [(word["word"], word["times"]) for word in self.profile()["words"]]

    def test_a_misread_word_comes_with_its_sentence_until_it_is_read_well(self):
        self.read(SCHOOL, "学校", segment_id=7)
        self.read(SCHOOL, "学校", segment_id=7)
        self.read(WATER, "水")
        self.assertEqual(self.profile()["words"], [
            {"word": "学校", "reading": "がっこう", "times": 2, "sentence": SCHOOL,
             "translation": "Tôi đến trường.", "segment_id": 7},
            {"word": "水", "reading": "みず", "times": 1, "sentence": WATER,
             "translation": None, "segment_id": None},
        ])
        self.read(SCHOOL, segment_id=7)
        self.assertEqual(self.words(), [("水", 1)])

    def test_a_reading_follows_the_sentence_or_is_left_out(self):
        self.read("映画を見ました。", "見")
        self.read("昨日、映画を見ました。", "映画")
        self.assertEqual(
            {word["word"]: word["reading"] for word in self.profile()["words"]},
            {"見": "", "映画": "えいが"},
        )

    def test_a_reading_that_failed_as_a_whole_changes_no_words(self):
        self.read(SCHOOL, "学校")
        self.read(SCHOOL, "学校へ行き", accuracy=10)
        self.assertEqual(self.words(), [("学校", 1)])

    def test_one_wrong_word_counts_even_when_it_pulls_the_score_down(self):
        self.read(SCHOOL, "学校", accuracy=45)
        self.assertEqual(self.words(), [("学校", 1)])

    def test_weeks_start_on_monday_in_vietnam(self):
        self.at(2026, 12, 27, 16, 59)  # Sunday 23:59 in Vietnam
        self.read(WATER, accuracy=60)
        self.at(2026, 12, 27, 17)  # Monday 00:00
        self.read(WATER, accuracy=80)
        self.read(WATER, accuracy=91)
        self.at(2026, 12, 30, 5)
        weeks = self.profile()["weeks"]
        self.assertEqual(len(weeks), 8)
        self.assertEqual(weeks[0], {"start": "2026-11-09", "accuracy": None, "attempts": 0})
        self.assertEqual(weeks[-2:], [
            {"start": "2026-12-21", "accuracy": 60, "attempts": 1},
            {"start": "2026-12-28", "accuracy": 86, "attempts": 2},
        ])
        self.at(2027, 3, 1)
        self.assertEqual(self.profile()["attempts"], 0)

    def test_each_learner_sees_only_their_own_profile(self):
        self.read(SCHOOL, "学校")
        self.person = "bob"
        self.assertEqual((self.profile()["attempts"], self.words()), (0, []))
        self.client.app.dependency_overrides.pop(require_firebase_owner)
        self.assertEqual(self.client.get("/pronunciation/profile").status_code, 401)

    def test_an_unknown_segment_or_a_failed_save_still_returns_the_score(self):
        self.assertEqual(self.read(SCHOOL, "学校", segment_id=999).status_code, 200)
        self.assertIsNone(self.profile()["words"][0]["segment_id"])
        with patch.object(evaluation, "save_attempt", side_effect=SQLAlchemyError("offline")):
            self.assertEqual(self.read(SCHOOL).json()["accuracy"], 80)
