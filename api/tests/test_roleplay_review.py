import json
import unittest
from unittest.mock import AsyncMock, patch

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from api.database import Base
from api.models.ai_usage import AiUsage
from api.models.roleplay import RoleplayMessage, RoleplayScenario
from api.routers import roleplay
from api.services import roleplay_review
from api.services.firebase_auth import require_firebase_owner
from api.services.gemini_service import RoleplayAIUnavailable
from api.tests.memory_db import use_memory_db

SAID = "コーヒーがください。"
REVIEW = {
    "praise": "Bạn chào rất tự nhiên.",
    "improvements": [{
        "original": SAID, "better": "コーヒーをください。",
        "translation": "Cho tôi cà phê.", "explanation": "Dùng を trước ください.",
    }],
    "next_step": "Luyện gọi món với を.",
}


class RoleplayReviewTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(roleplay.router)
        self.person = "alice"
        app.dependency_overrides[require_firebase_owner] = lambda: self.person
        self.engine = use_memory_db(app, self)
        AiUsage.__table__.drop(self.engine)
        Base.metadata.create_all(self.engine)
        with Session(self.engine) as db:
            db.add(RoleplayScenario(id=1, title="Quán cà phê", description="Gọi món."))
            db.commit()
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.session = self.client.post("/roleplay/session", json={"scenario_id": 1}).json()["id"]
        self.path = f"/roleplay/session/{self.session}/review"
        # Gemini itself is replaced; parsing its answer is still tested.
        self.answer = REVIEW
        self.asked = []

        async def ask(contents, config, parse, hedge_delay=None):
            self.asked.append(json.loads(contents))
            return parse(json.dumps(self.answer))

        self.enterContext(patch.object(roleplay_review, "ask_gemini", ask))

    def say(self, *turns):
        with Session(self.engine) as db:
            for role, content, correction in turns:
                db.add(RoleplayMessage(session_id=self.session, role=role, content=content,
                                       grammar_correction=correction))
            db.commit()

    def turns_used(self):
        with Session(self.engine) as db:
            return db.scalar(select(AiUsage.used)) or 0

    def saved(self):
        return self.client.get(f"/roleplay/history/{self.session}").json()["review"]

    def test_a_review_is_saved_until_the_conversation_goes_on(self):
        self.say(("user", SAID, None), ("assistant", "かしこまりました。", {
            "error": "がください", "correction": "をください", "explanation": ""}))
        self.assertIsNone(self.saved())
        for _ in range(2):
            self.assertEqual(self.client.post(self.path).json(), REVIEW)
        self.assertEqual((len(self.asked), self.turns_used()), (1, 1))
        self.assertEqual(self.asked[0], {
            "conversation": [{"speaker": "learner", "text": SAID},
                             {"speaker": "partner", "text": "かしこまりました。"}],
            "already_corrected": ["がください"],
        })
        self.assertEqual(self.saved(), REVIEW)

        self.say(("user", "ありがとう。", None))
        self.assertIsNone(self.saved())
        self.client.post(self.path).raise_for_status()
        self.assertEqual((len(self.asked), self.saved()), (2, REVIEW))

    def test_sentences_the_learner_never_said_are_left_out(self):
        self.say(("user", SAID, None), ("assistant", "はい。", None))
        good = REVIEW["improvements"][0]
        self.answer = {**REVIEW, "improvements": [
            {**good, "original": "紅茶がください。"}, {**good, "better": SAID},
            {**good, "original": "はい。"}, {**good, "original": " "}, good, good, good, good]}
        self.assertEqual(self.client.post(self.path).json()["improvements"], [good] * 3)

    def test_an_empty_conversation_uses_no_turn(self):
        self.assertEqual(self.client.post(self.path).status_code, 409)
        self.assertEqual((self.asked, self.turns_used()), ([], 0))

    def test_a_failed_review_gives_the_turn_back(self):
        self.say(("user", SAID, None))
        with patch.object(roleplay, "review_conversation",
                          AsyncMock(side_effect=RoleplayAIUnavailable(10))):
            self.assertEqual(self.client.post(self.path).status_code, 503)
        self.assertEqual((self.turns_used(), self.saved()), (0, None))

    def test_a_busy_service_is_asked_once_more_but_an_empty_quota_is_not(self):
        self.say(("user", SAID, None))
        busy, quota = RoleplayAIUnavailable(10), RoleplayAIUnavailable(60)
        review = roleplay_review.SessionReviewResp(**REVIEW)
        for answers, status, calls in (([busy, review], 200, 2), ([quota, review], 503, 1)):
            with self.subTest(status=status), patch.object(
                roleplay_review, "ask_gemini", AsyncMock(side_effect=answers)
            ) as ask, patch.object(roleplay_review, "_RETRY_SECONDS", 0):
                self.assertEqual(self.client.post(self.path).status_code, status)
                self.assertEqual(ask.await_count, calls)
            self.say(("user", SAID, None))

    def test_only_the_learner_who_chatted_gets_the_review(self):
        self.say(("user", SAID, None))
        self.person = "bob"
        self.assertEqual(self.client.post(self.path).status_code, 404)
        self.client.app.dependency_overrides.clear()
        self.assertEqual(self.client.post(self.path).status_code, 401)
        self.assertEqual(self.asked, [])
