import asyncio
import json
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from google.genai import errors
from api.services import gemini_service


class FakeClient:
    def __init__(self, calls, failures, **kwargs):
        self.calls, self.failures = calls, failures
        self.aio = self
        self.models = self

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return False

    async def generate_content(self, **kwargs):
        self.calls.append(kwargs['model'])
        code = self.failures.pop(0)
        if code:
            raise errors.APIError(code, {'error': {'code': code, 'message': 'unavailable'}})
        return SimpleNamespace(text=json.dumps({'ai_reply': 'こんにちは。', 'suggestions': []}))


class RoleplayFallbackTests(unittest.TestCase):
    def run_reply(self, failures):
        calls = []
        def client(**kwargs):
            return FakeClient(calls, failures, **kwargs)
        with patch.object(gemini_service, '_GEMINI_KEY_POOL', ['key']), patch.object(
            gemini_service.genai, 'Client', side_effect=client
        ), patch.dict('os.environ', GEMINI_ROLEPLAY_MODEL='primary', GEMINI_ROLEPLAY_FALLBACK_MODEL='fallback', GEMINI_MODEL='last'):
            try:
                result = asyncio.run(gemini_service.RoleplayAIService.generate_reply(
                    'Cafe', '', 'plain', [], 'こんにちは'))
                return calls, result
            except gemini_service.RoleplayAIUnavailable:
                return calls, None

    def test_transient_failure_uses_fallback(self):
        calls, result = self.run_reply([503, None])
        self.assertEqual(calls, ['primary', 'fallback'])
        self.assertEqual(result.ai_reply, 'こんにちは。')

    def test_bad_key_or_billing_failure_does_not_retry(self):
        for code in (400, 401, 402, 403):
            with self.subTest(code=code):
                calls, result = self.run_reply([code])
                self.assertEqual(calls, ['primary'])
                self.assertIsNone(result)

    def test_both_models_unavailable_reports_failure(self):
        calls, result = self.run_reply([503, 503, 503, 503])
        self.assertEqual(calls, ['primary', 'fallback', 'gemini-3.5-flash-lite', 'last'])
        self.assertIsNone(result)

    def test_quota_or_unavailable_model_uses_fallback(self):
        for code in (429, 404):
            with self.subTest(code=code):
                calls, result = self.run_reply([code, None])
                self.assertEqual(calls, ['primary', 'fallback'])
                self.assertIsNotNone(result)
