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
from api.render_api import app as render_app
from api.models.ai_usage import AiUsage
from api.models.youtube_check_history import YoutubeCheckAttempt, YoutubeTranscriptSnapshot
from api.models.youtube_notebook import YoutubeNotebookEntry
from api.routers import youtube_check_history, youtube_check_score, youtube_notebook, youtube_subtitles
from api.services import youtube_identity
from api.services.youtube_subtitles import BilingualCues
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
        YoutubeTranscriptSnapshot.__table__.create(engine)
        YoutubeNotebookEntry.__table__.create(engine)
        AiUsage.__table__.create(engine)
        self.engine = engine

        def open_db():
            with Session(engine) as db:
                yield db

        app = FastAPI()
        app.include_router(youtube_check_history.router)
        app.include_router(youtube_check_score.router)
        app.include_router(youtube_subtitles.router)
        app.include_router(youtube_notebook.router)
        app.dependency_overrides[get_db] = open_db
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.enterContext(patch.object(youtube_identity, "_cert_cache", None))
        self.cert_request = self.enterContext(patch.object(youtube_identity, "Request"))
        self.cert_request.return_value.return_value = SimpleNamespace(
            status=200, data=self.certs, headers={},
        )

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

    def score(self, headers, attempt_id=None, audio=None, transcript=None):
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
                **(transcript or {}),
            },
            files={"audio": ("take.wav", audio if audio is not None else wav(b"\x10\x02"))},
        )

    def history(self, headers):
        return self.client.get("/youtube/check/history", headers=headers)

    def test_notebook_deduplicates_preserves_context_and_scopes_delete(self):
        alice, bob = self.auth(), self.auth("person-B")
        path = "/youtube/notebook"
        draft = {
            "word": "勉強", "reading": "べんきょう", "meaning": "học",
            "sentence": "日本語を勉強します。", "translation": "Tôi học tiếng Nhật.",
            "video_id": "9FTKDAXKpKY", "start_ms": 24011,
        }
        self.assertEqual(self.client.get(path).status_code, 401)
        self.assertEqual(self.client.post(path, json=draft).status_code, 401)
        saved = self.client.post(path, headers=alice, json=draft)
        self.assertEqual(saved.status_code, 201)
        entry = saved.json()
        self.assertEqual(entry, {**draft, "id": entry["id"]})
        self.assertEqual(self.client.post(
            path, headers=alice, json={**draft, "start_ms": 29000}
        ).status_code, 409)
        self.assertEqual(self.client.get(path, headers=bob).json()["entries"], [])
        item_path = f"{path}/{entry['id']}"
        self.assertEqual(self.client.delete(item_path, headers=bob).status_code, 404)
        self.assertEqual(self.client.get(path, headers=alice).json()["entries"], [entry])
        self.assertEqual(self.client.post(path, headers=bob, json=draft).status_code, 201)
        self.assertEqual(self.client.delete(item_path, headers=alice).status_code, 204)
        self.assertEqual(self.client.get(path, headers=alice).json()["entries"], [])
        self.assertEqual(len(self.client.get(path, headers=bob).json()["entries"]), 1)

    def test_notebook_tokenizes_inflected_subtitles_without_losing_text(self):
        sentence = "昨日、本を読みました。\n面白い。"
        words = self.client.post("/youtube/notebook/words", json={"sentence": sentence}).json()
        self.assertEqual("".join(word["text"] for word in words), sentence)
        self.assertIn({"text": "読み", "lookup": "読む"}, words)
        self.assertIn({"text": "。", "lookup": None}, words)

    def test_cached_firebase_certificates_still_validate_every_token(self):
        self.cert_request.return_value.return_value.headers = {"Cache-Control": "public, max-age=60"}
        self.assertEqual(self.history(self.auth()).status_code, 200)
        expired = self.auth(iat=10, auth_time=9, exp=11)
        self.assertEqual(self.history(expired).status_code, 401)
        self.assertEqual(self.history(self.auth("person-B")).status_code, 200)
        self.cert_request.assert_called_once()

    def test_render_api_requires_verified_team_account_and_excludes_admin(self):
        self.enterContext(patch.dict(
            render_app.dependency_overrides,
            {get_db: self.client.app.dependency_overrides[get_db]},
        ))
        client = TestClient(render_app)
        self.addCleanup(client.close)
        allowed = self.auth(email="TEAM@example.com", email_verified=True)
        unverified = self.auth(email="team@example.com", email_verified=False)
        other = self.auth(email="other@example.com", email_verified=True)
        with patch.dict(os.environ, YOUTUBE_TEAM_EMAILS="team@example.com"):
            self.assertEqual(client.get("/youtube/notebook", headers=allowed).status_code, 200)
            for headers in (unverified, other):
                self.assertEqual(client.get("/youtube/notebook", headers=headers).status_code, 403)
            self.assertEqual(client.post("/youtube/check/score").status_code, 401)
            self.assertEqual(client.delete("/roleplay/scenarios/1", headers=allowed).status_code, 404)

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

    def test_reopens_original_uploaded_subtitles_for_the_owner_only(self):
        alice, bob = self.auth(), self.auth("person-B")
        span = {"video_id": "9FTKDAXKpKY", "start_ms": 24011, "end_ms": 36789}

        def upload(text):
            srt = f"1\n00:00:25,001 --> 00:00:30,012\n{text}\n".encode()
            return self.client.post(
                "/youtube/transcript", headers=alice, data=span,
                files={"file": ("lesson.srt", srt)},
            ).raise_for_status().json()

        original = upload("こんにちは。")
        newer = upload("おはよう。")
        self.assertNotEqual(original["transcript"]["id"], newer["transcript"]["id"])
        self.assertEqual(upload("こんにちは。"), original)
        attempt = uuid4()
        self.score(
            alice, attempt, audio=wav(b"\0\0"),
            transcript={
                "transcript_id": original["transcript"]["id"],
                "transcript_revision": original["transcript"]["revision"],
            },
        ).raise_for_status()
        path = f"/youtube/check/history/{attempt}/transcript"
        self.assertEqual(self.client.get(path, headers=alice).json(), original)
        self.assertEqual(self.client.get(path, headers=bob).status_code, 404)
        self.assertEqual(self.client.get(path).status_code, 401)
        old_entry = uuid4()
        self.score(alice, old_entry, audio=wav(b"\0\0")).raise_for_status()
        old_path = f"/youtube/check/history/{old_entry}/transcript"
        self.assertEqual(self.client.get(old_path, headers=alice).status_code, 204)

    def test_generation_and_edits_keep_the_version_used_in_history(self):
        alice, bob = self.auth(), self.auth("person-B")
        clip = {"video_id": "9FTKDAXKpKY", "start_ms": 24011, "end_ms": 36789}
        cues = [{
            "start_ms": 25123, "end_ms": 28002, "text_ja": "こんにちは。",
            "translation_vi": "Xin chào.",
        }]
        path = "/youtube/transcript/generate"
        with patch.object(youtube_subtitles, "generate_youtube_cues",
                          return_value=BilingualCues.model_validate({"cues": cues})) as generate:
            self.assertEqual(self.client.post(path, json=clip).status_code, 401)
            initial = self.client.post(path, headers=alice, json=clip).raise_for_status().json()
            self.assertEqual(initial["cues"][0]["translation_vi"], "Xin chào.")
            self.assertEqual(initial["transcript"]["revision"], 1)
            self.assertEqual(self.client.post(path, headers=alice, json=clip).json(), initial)
            generate.assert_called_once_with("9FTKDAXKpKY", 24011, 36789)

        current = "/youtube/transcript/current"
        self.assertEqual(self.client.get(current, headers=alice, params=clip).json(), initial)
        self.assertEqual(self.client.get(current, headers=bob, params=clip).status_code, 204)

        attempt = uuid4()
        version = initial["transcript"]
        self.score(alice, attempt, audio=wav(b"\0\0"), transcript={
            "transcript_id": version["id"], "transcript_revision": 1,
        }).raise_for_status()
        edit = {
            "video_id": clip["video_id"], "range": initial["range"],
            "transcript": version,
            "cues": [{**cues[0], "translation_vi": "Chào bạn nhé."}],
        }

        def save(headers, draft):
            contents = json.dumps(draft, ensure_ascii=False).encode("utf-8-sig")
            return self.client.post("/youtube/transcript/revisions", headers=headers, data=clip,
                                    files={"file": ("edit.json", contents)})

        self.assertEqual(save(bob, edit).status_code, 404)
        wrong_clip = {**edit, "range": {"start_ms": 23000, "end_ms": 36789}}
        self.assertEqual(save(alice, wrong_clip).status_code, 422)
        invalid_cue = {**edit, "cues": [{**cues[0], "end_ms": 40000}]}
        self.assertEqual(save(alice, invalid_cue).status_code, 422)
        saved = save(alice, edit).raise_for_status().json()
        self.assertEqual(saved["transcript"]["id"], version["id"])
        self.assertEqual(saved["transcript"]["revision"], 2)
        self.assertEqual(saved["cues"][0]["translation_vi"], "Chào bạn nhé.")
        self.assertEqual(save(alice, edit).status_code, 409)
        self.assertEqual(self.client.get(current, headers=alice, params=clip).json(), saved)
        original_path = f"/youtube/check/history/{attempt}/transcript"
        self.assertEqual(self.client.get(original_path, headers=alice).json(), initial)

    def test_generation_without_a_key_leaves_no_snapshot(self):
        clip = {"video_id": "9FTKDAXKpKY", "start_ms": 24011, "end_ms": 36789}
        with patch.dict(os.environ, GEMINI_API_KEY="", GEMINI_API_KEYS=""):
            result = self.client.post("/youtube/transcript/generate", headers=self.auth(), json=clip)
        self.assertEqual(result.status_code, 503)
        self.assertEqual(self.client.get("/youtube/transcript/current",
                                         headers=self.auth(), params=clip).status_code, 204)

    def test_generation_payment_failure_is_actionable_and_leaves_no_snapshot(self):
        clip = {"video_id": "9FTKDAXKpKY", "start_ms": 24011, "end_ms": 36789}
        message = "Dịch vụ tạo phụ đề đã hết số dư Gemini. Bạn có thể tải phụ đề SRT/VTT để tiếp tục."
        with patch.object(youtube_subtitles, "generate_youtube_cues", side_effect=
                          youtube_subtitles.YoutubeGenerationError(503, message)) as generate:
            result = self.client.post("/youtube/transcript/generate", headers=self.auth(), json=clip)
        self.assertEqual(result.status_code, 503)
        self.assertEqual(result.json()["detail"], message)
        generate.assert_called_once()
        self.assertEqual(self.client.get("/youtube/transcript/current",
                                         headers=self.auth(), params=clip).status_code, 204)
