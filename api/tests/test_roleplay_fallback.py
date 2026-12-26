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
        ), patch.dict('os.environ', GEMINI_MODEL='primary', GEMINI_ROLEPLAY_FALLBACK_MODEL='fallback'):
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

    def test_primary_quota_uses_fallback(self):
        # Gemini counts quota per model, so the fallback may still answer.
        calls, result = self.run_reply([429, None])
        self.assertEqual(calls, ['primary', 'fallback'])
        self.assertEqual(result.ai_reply, 'こんにちは。')

    def test_quota_on_both_models_reports_failure(self):
        calls, result = self.run_reply([429, 429])
        self.assertEqual(calls, ['primary', 'fallback'])
        self.assertIsNone(result)

    def test_bad_key_or_billing_failure_does_not_retry(self):
        for code in (400, 401, 402, 403):
            with self.subTest(code=code):
                calls, result = self.run_reply([code])
                self.assertEqual(calls, ['primary'])
                self.assertIsNone(result)

    def test_both_models_unavailable_reports_failure(self):
        calls, result = self.run_reply([503, 503])
        self.assertEqual(calls, ['primary', 'fallback'])
        self.assertIsNone(result)


class RoleplayGrammarTests(unittest.TestCase):
    def test_broken_choice_question_is_repaired(self):
        fix = gemini_service._fix_keigo_slips
        self.assertEqual(fix('ホットとアイス、どちらなさいますか？'), 'ホットとアイス、どちらになさいますか？')
        self.assertEqual(fix('どちらにななさいますか。'), 'どちらになさいますか。')
        self.assertEqual(fix('どのサイズなさいますか？'), 'どのサイズになさいますか？')
        self.assertEqual(fix('ホットとなさいますか？'), 'ホットになさいますか？')
        self.assertEqual(fix('店内で召し上がりですか？'), '店内でお召し上がりですか？')
        for correct in ('店内でお召し上がりですか？', '何を召し上がりますか？', 'どちらになさいますか？', 'サイズはいかがなさいますか？', '何をなさいますか？'):
            self.assertEqual(fix(correct), correct)


class RoleplayPolitenessTests(unittest.TestCase):
    def test_casual_mode_keeps_staff_polite(self):
        plain = gemini_service._politeness_rule('plain')
        self.assertIn('stays polite', plain)
        self.assertNotEqual(plain, gemini_service._politeness_rule('keigo'))
        self.assertNotIn('plain form', gemini_service._politeness_rule('keigo'))


class RoleplayRoleTests(unittest.TestCase):
    def test_prompt_names_both_roles_when_they_are_swapped(self):
        # Same wording as _scenarioContext in roleplay_chat_screen.dart.
        context = (
            'Bạn đang gọi đồ uống tại một quán cà phê. Người học đóng vai Nhân viên quán. '
            'AI đóng vai Khách gọi món (Tại quán cà phê). Lời mở đầu của AI: すみません。')
        prompts = []

        class Client(FakeClient):
            async def generate_content(self, **kwargs):
                prompts.append(kwargs['config'].system_instruction)
                return await super().generate_content(**kwargs)

        with patch.object(gemini_service, '_GEMINI_KEY_POOL', ['key']), patch.object(
            gemini_service.genai, 'Client', side_effect=lambda **kwargs: Client([], [None], **kwargs)
        ):
            asyncio.run(gemini_service.RoleplayAIService.generate_reply(
                'Cafe', context, 'keigo', [], 'かしこまりました。'))
        self.assertIn('you are Khách gọi món; the learner is Nhân viên quán.', prompts[0])
        self.assertIn('Every suggestion is spoken by Nhân viên quán to Khách gọi món', prompts[0])

    def test_description_without_roles_adds_nothing(self):
        self.assertEqual(gemini_service._role_rule('Một cuộc trò chuyện.'), '')
        self.assertEqual(gemini_service._role_rule(''), '')


class SlowPrimaryClient:
    """Primary hangs (never answers); fallback answers at once."""

    def __init__(self, calls, cancelled, **kwargs):
        self.calls, self.cancelled = calls, cancelled
        self.aio = self
        self.models = self

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return False

    async def generate_content(self, **kwargs):
        self.calls.append(kwargs['model'])
        if kwargs['model'] == 'primary':
            try:
                await asyncio.sleep(30)
            except asyncio.CancelledError:
                self.cancelled.append('primary')
                raise
        return SimpleNamespace(text=json.dumps({'ai_reply': '速い返事。', 'suggestions': []}))


class RoleplayHedgeTests(unittest.TestCase):
    def test_slow_primary_is_hedged_by_fallback(self):
        calls, cancelled = [], []

        def client(**kwargs):
            return SlowPrimaryClient(calls, cancelled, **kwargs)

        async def run():
            started = asyncio.get_running_loop().time()
            result = await gemini_service.RoleplayAIService.generate_reply(
                'Cafe', '', 'plain', [], 'こんにちは')
            return result, asyncio.get_running_loop().time() - started

        with patch.object(gemini_service, '_GEMINI_KEY_POOL', ['key']), patch.object(
            gemini_service, '_HEDGE_DELAY_SECONDS', 0.05), patch.object(
            gemini_service.genai, 'Client', side_effect=client
        ), patch.dict('os.environ', GEMINI_MODEL='primary', GEMINI_ROLEPLAY_FALLBACK_MODEL='fallback'):
            result, elapsed = asyncio.run(run())

        self.assertEqual(result.ai_reply, '速い返事。')
        self.assertEqual(calls, ['primary', 'fallback'])
        self.assertEqual(cancelled, ['primary'])
        self.assertLess(elapsed, 2)

    def test_quota_on_first_key_rotates_to_next_key(self):
        calls, keys = [], []
        failures = {'key1': [429], 'key2': [None]}

        def client(api_key, **kwargs):
            keys.append(api_key)
            return FakeClient(calls, failures[api_key])

        with patch.object(gemini_service, '_GEMINI_KEY_POOL', ['key1', 'key2']), patch.object(
            gemini_service.genai, 'Client', side_effect=client
        ), patch.dict('os.environ', GEMINI_MODEL='primary', GEMINI_ROLEPLAY_FALLBACK_MODEL='fallback'):
            result = asyncio.run(gemini_service.RoleplayAIService.generate_reply(
                'Cafe', '', 'plain', [], 'こんにちは'))

        self.assertEqual(result.ai_reply, 'こんにちは。')
        self.assertEqual(keys, ['key1', 'key2'])
        self.assertEqual(calls, ['primary', 'primary'])
