import json
import os
import time
import unittest
from types import SimpleNamespace
from unittest.mock import patch
from uuid import uuid4

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi import FastAPI
from fastapi.testclient import TestClient
from google.auth import crypt, jwt
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from api.database import get_db
from api.models.youtube_check_history import YoutubeCheckAttempt
from api.routers import youtube_check_history, youtube_check_score
from api.services import youtube_identity
from api.tests.test_youtube_check_score import wav


class YoutubeCheckHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        cls.signer = crypt.RSASigner.from_string(key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ), key_id="test-key")
        public_key = key.public_key().public_bytes(
            serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo
        )
        cls.certs = json.dumps({"test-key": public_key.decode()}).encode()

    def setUp(self):
        engine = create_engine(
            "sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool
        )
        self.addCleanup(engine.dispose)
        YoutubeCheckAttempt.__table__.create(engine)
        self.engine = engine

        def open_db():
            with Session(engine) as db:
                yield db

        app = FastAPI()
        app.include_router(youtube_check_history.router)
        app.include_router(youtube_check_score.router)
        app.dependency_overrides[get_db] = open_db
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        request_mock = patch.object(youtube_identity, "Request")
        mock = request_mock.start()
        mock.return_value.return_value = SimpleNamespace(status=200, data=self.certs)
        self.addCleanup(request_mock.stop)

    def auth(self, uid="person-A", **overrides):
        now = int(time.time())
        project = youtube_identity.PROJECTS[0]
        claims = {
            "sub": uid,
            "aud": project,
            "iss": f"https://securetoken.google.com/{project}",
            "iat": now - 1,
            "auth_time": now - 2,
            "exp": now + 3600,
            **overrides,
        }
        token = jwt.encode(self.signer, claims).decode()
        return {"Authorization": f"Bearer {token}"}

    def score(self, headers, attempt_id=None, audio=None):
        return self.client.post(
            "/youtube/check/score",
            headers=headers,
            data={
                "video_id": "9FTKDAXKpKY",
                "title": "日本語 Demo",
                "start_ms": 24011,
                "end_ms": 36789,
                "reference_text": "こんにちは。",
                "transcript_id": "youtube_demo",
                "transcript_revision": 2,
                "attempt_id": str(attempt_id or uuid4()),
            },
            files={"audio": ("take.wav", audio if audio is not None else wav(b"\x10\x02"))},
        )

    def history(self, headers):
        return self.client.get("/youtube/check/history", headers=headers)

    def test_history_is_account_scoped_and_preserves_null_scores_and_milliseconds(self):
        alice, bob = self.auth(), self.auth("person-B")
        with patch.dict(os.environ, AZURE_SPEECH_KEY="test"), patch.object(
            youtube_check_score, "recognize_japanese", return_value="こんにちは。"
        ) as recognize:
            attempt = uuid4()
            self.assertEqual(self.score(alice, attempt).json()["score"], 100)
            self.assertEqual(self.score(alice, attempt).status_code, 409)
            recognize.side_effect = RuntimeError("speech service failed")
            self.assertIsNone(self.score(alice).json()["score"])
            self.assertIsNone(self.score(bob, attempt, audio=wav(b"\0\0")).json()["score"])
            self.assertEqual(recognize.call_count, 2)

        alice_entries = self.history(alice).json()["entries"]
        self.assertCountEqual([entry["score"] for entry in alice_entries], [100, None])
        for entry in alice_entries:
            self.assertEqual(
                (entry["video_id"], entry["title"], entry["start_ms"], entry["end_ms"]),
                ("9FTKDAXKpKY", "日本語 Demo", 24011, 36789),
            )
        self.assertEqual(len(self.history(bob).json()["entries"]), 1)
        self.assertIsNone(self.history(bob).json()["entries"][0]["score"])
        with Session(self.engine) as db:
            rows = db.scalars(select(YoutubeCheckAttempt)).all()
            self.assertEqual(len(rows), 3)
            self.assertTrue(all(
                (row.transcript_id, row.transcript_revision) == ("youtube_demo", 2)
                for row in rows
            ))

    def test_missing_expired_and_wrong_project_or_issuer_cannot_access_history(self):
        for headers in (
            {},
            self.auth(exp=int(time.time()) - 10),
            self.auth(aud="different-project"),
            self.auth(iss="https://securetoken.google.com/different-project"),
        ):
            self.assertEqual(self.history(headers).status_code, 401)
            self.assertEqual(self.score(headers).status_code, 401)
        self.assertEqual(self.history(self.auth()).json(), {
            "entries": [], "next_offset": None,
        })
