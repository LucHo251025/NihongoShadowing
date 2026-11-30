import io
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.testclient import TestClient

from api.routers import tts


class TTSCacheTests(unittest.TestCase):
    def test_cached_sample_is_served_with_cors_on_windows_stdout(self):
        app = FastAPI()
        app.add_middleware(CORSMiddleware, allow_origins=['http://localhost:8081'])
        app.include_router(tts.router)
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
