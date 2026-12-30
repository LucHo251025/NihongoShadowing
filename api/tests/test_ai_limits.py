import os
import unittest
from datetime import date
from unittest.mock import AsyncMock, patch

from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from api.database import Base
from api.models.ai_usage import AiUsage
from api.models.roleplay import RoleplayScenario
from api.routers import evaluation, roleplay, tts, youtube_check_score, youtube_subtitles
from api.services import ai_limits
from api.services.firebase_auth import require_firebase_owner, require_learner
from api.services.gemini_service import RoleplayAIUnavailable
from api.tests.memory_db import use_memory_db
from api.tests.test_youtube_check_score import wav


class AiLimitTests(unittest.TestCase):
    def setUp(self):
        self.app = FastAPI()
        for module in (evaluation, roleplay, tts, youtube_check_score, youtube_subtitles):
            self.app.include_router(module.router)
        self.learner = "alice"
        for identity in (require_learner, require_firebase_owner):
            self.app.dependency_overrides[identity] = lambda: self.learner
        self.engine = use_memory_db(self.app, self)
        self.client = TestClient(self.app)
        self.addCleanup(self.client.close)

    def used(self):
        with Session(self.engine) as db:
            return sum(db.scalars(select(AiUsage.used)))

    def take(self, account="alice", kind="chat", error=None):
        with Session(self.engine) as db, ai_limits.ai_turn(db, account, kind):
            if error:
                raise error

    def limit(self, **values):
        self.enterContext(patch.dict(os.environ, values))

    def test_stops_at_the_limit_for_one_learner_one_feature_and_one_day(self):
        self.limit(AI_DAILY_CHAT="2")
        self.take()
        self.take()
        with self.assertRaises(HTTPException) as refused:
            self.take()
        self.assertEqual(refused.exception.status_code, 429)
        self.assertIn("2 lượt chat với AI", refused.exception.detail)
        self.assertEqual(self.used(), 2)
        self.take(account="Alice")  # another uid, although only the case differs
        self.take(kind="voice")
        with patch.object(ai_limits, "_today", return_value=date(2100, 1, 1)):
            self.take()

    def test_a_failed_service_gives_the_turn_back(self):
        for error in (HTTPException(503), RuntimeError("offline")):
            with self.assertRaises(type(error)):
                self.take(error=error)
            self.assertEqual(self.used(), 0)
        # Silence was still sent to the paid service.
        with self.assertRaises(HTTPException):
            self.take(error=HTTPException(422))
        self.assertEqual(self.used(), 1)

    def test_zero_turns_a_feature_off_and_a_typo_keeps_the_default(self):
        self.limit(AI_DAILY_CHAT="0", AI_DAILY_VOICE="many")
        with self.assertRaises(HTTPException):
            self.take()
        self.take(kind="voice")

    def test_chat(self):
        self.limit(AI_DAILY_CHAT="1")
        Base.metadata.create_all(self.engine)
        with Session(self.engine) as db:
            db.add(RoleplayScenario(id=1, title="Quán cà phê"))
            db.commit()
        session = self.client.post(
            "/roleplay/session", json={"scenario_id": 1, "user_id": 1, "mode": "plain"}
        ).raise_for_status().json()
        message = {"session_id": session.get("id", session.get("session_id")), "message": "こんにちは"}
        reply = AsyncMock(side_effect=[
            RoleplayAIUnavailable(10),
            roleplay.schemas_roleplay.ChatResponseResp(ai_reply="はい", suggestions=[]),
        ])
        with patch.object(roleplay.RoleplayAIService, "generate_reply", reply):
            answers = [self.client.post("/roleplay/chat", json=message) for _ in range(3)]
        self.assertEqual([a.status_code for a in answers], [503, 200, 429])
        # The app would show this header as a short wait.
        self.assertNotIn("retry-after", answers[2].headers)
        self.assertEqual(reply.await_count, 2)

    def test_speech_scoring_and_flashcards_share_one_limit(self):
        self.limit(AI_DAILY_SPEECH="2")
        score = evaluation.SentenceScore(90, 90, 90, "はい", [])
        with patch.object(evaluation, "_score_sentence", AsyncMock(return_value=score)), patch.object(
            evaluation, "_assess_flashcard", AsyncMock(return_value={"status": "no_speech"})
        ) as flashcard:
            codes = [
                self.client.post("/evaluate/shadowing", data={"expected_text": "はい"}).status_code,
                self.client.post("/evaluate/", data={"expected_text": "はい"}).status_code,
                self.client.post("/evaluate/flashcard", data={"word": "本"},
                                 files={"audio": ("a.wav", wav(b"\x10\x02"))}).status_code,
            ]
        self.assertEqual(codes, [200, 200, 429])
        flashcard.assert_not_awaited()

    def test_only_new_sample_voices_use_a_turn(self):
        self.limit(AI_DAILY_VOICE="1")
        cached = iter([None, b"saved", None])
        with patch.object(tts, "_read_cached_audio", side_effect=lambda _: next(cached)), patch.object(
            tts, "_write_cached_audio"
        ), patch.object(tts, "_synthesize_sample", AsyncMock(return_value=(b"new", "azure"))):
            codes = [self.client.post("/tts/sample", json={"text": "本"}).status_code for _ in range(3)]
        self.assertEqual(codes, [200, 200, 429])

    def test_youtube_scoring_and_subtitles(self):
        self.limit(AI_DAILY_YOUTUBE_CHECK="1", AI_DAILY_SUBTITLES="0", AZURE_SPEECH_KEY="test")
        clip = {"video_id": "9FTKDAXKpKY", "start_ms": 0, "end_ms": 2000}

        def score():
            return self.client.post(
                "/youtube/check/score", data={**clip, "reference_text": "はい"},
                files={"audio": ("a.wav", wav(b"\x10\x02"))},
            ).status_code

        with patch.object(youtube_check_score, "recognize_japanese", return_value="はい") as recognize:
            self.assertEqual(score(), 401)  # nobody is signed in
            with patch.object(youtube_check_score, "require_youtube_account", return_value="alice"):
                self.assertEqual([score(), score()], [200, 429])
        recognize.assert_called_once()

        Base.metadata.create_all(self.engine)
        with patch.object(youtube_subtitles, "require_youtube_account", return_value="alice"), patch.object(
            youtube_subtitles, "generate_youtube_cues"
        ) as generate:
            self.assertEqual(
                self.client.post("/youtube/transcript/generate", json=clip).status_code, 429)
        generate.assert_not_called()
