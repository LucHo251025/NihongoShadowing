import io
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import AsyncMock, patch

import httpx
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.testclient import TestClient

from api.routers import tts
from api.services.firebase_auth import require_learner
from api.tests.memory_db import use_memory_db


class TTSCacheTests(unittest.TestCase):
    def test_cached_sample_is_served_with_cors_on_windows_stdout(self):
        app = FastAPI()
        app.add_middleware(CORSMiddleware, allow_origins=['http://localhost:8081'])
        app.include_router(tts.router)
        app.dependency_overrides[require_learner] = lambda: "learner"
        use_memory_db(app, self)
        payload = {'text': 'こんにちは', 'speed': 0.9}
        headers = {'Origin': 'http://localhost:8081'}
        with tempfile.TemporaryDirectory() as folder, io.TextIOWrapper(
            io.BytesIO(), encoding='cp1252'
        ) as stdout, redirect_stdout(stdout), TestClient(app) as client:
            with patch.object(tts, '_CACHE_DIR', Path(folder)), patch.object(
                tts, 'AZURE_SPEECH_KEY', ''
            ), patch.object(tts, 'GOOGLE_API_KEY', ''), patch.object(
                tts, '_gtts_tts', return_value=b'sample-audio'
            ) as generate:
                first = client.post('/tts/sample', json=payload, headers=headers)
                second = client.post('/tts/sample', json=payload, headers=headers)

        generate.assert_called_once()
        for response in (first, second):
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.headers['content-type'], 'audio/mpeg')
            self.assertEqual(response.headers['access-control-allow-origin'], headers['Origin'])
            self.assertEqual(response.content, b'sample-audio')
        self.assertEqual(second.headers['x-tts-source'], 'cache')

    def test_backup_voice_is_not_kept_when_azure_fails(self):
        app = FastAPI()
        app.include_router(tts.router)
        app.dependency_overrides[require_learner] = lambda: "learner"
        use_memory_db(app, self)
        payload = {'text': 'こんにちは', 'speed': 0.9}
        azure = AsyncMock(side_effect=[RuntimeError('offline'), b'azure-audio'])
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(
            io.StringIO()
        ), TestClient(app) as client, patch.object(
            tts, '_CACHE_DIR', Path(folder)
        ), patch.object(tts, 'AZURE_SPEECH_KEY', 'test'), patch.object(
            tts, 'GOOGLE_API_KEY', ''
        ), patch.object(tts, '_azure_tts', azure), patch.object(
            tts, '_gtts_tts', return_value=b'backup-audio'
        ):
            answers = [client.post('/tts/sample', json=payload) for _ in range(3)]

        self.assertEqual(
            [(a.headers['x-tts-source'], a.content) for a in answers],
            [('gtts', b'backup-audio'), ('azure', b'azure-audio'), ('cache', b'azure-audio')],
        )

    def test_clips_from_another_voice_are_not_reused(self):
        def key(azure):
            with patch.object(tts, 'AZURE_SPEECH_KEY', azure), patch.object(
                tts, 'GOOGLE_API_KEY', ''
            ):
                return tts._cache_key('学生', 0.85, 'female')

        self.assertNotEqual(key(''), key('test'))
        with patch.object(tts, 'AZURE_OUTPUT_FORMAT', 'another-format'):
            other_format = key('test')
        self.assertNotEqual(other_format, key('test'))


class AzureSpeechTests(unittest.IsolatedAsyncioTestCase):
    async def test_asks_for_24_khz_and_rejects_empty_audio(self):
        replies = [httpx.Response(200, content=b'audio'), httpx.Response(200)]
        with redirect_stdout(io.StringIO()), patch.object(
            httpx.AsyncClient, 'post', AsyncMock(side_effect=replies)
        ) as post:
            self.assertEqual(await tts._azure_tts('学生', 1.0, 'female'), b'audio')
            self.assertIn('24khz', post.call_args.kwargs['headers']['X-Microsoft-OutputFormat'])
            with self.assertRaises(RuntimeError):
                await tts._azure_tts('学生', 1.0, 'female')
