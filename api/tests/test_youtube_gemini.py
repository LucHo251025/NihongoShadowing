import json
import unittest
from unittest.mock import patch

import httpx
from google import genai
from google.genai import types

from api.services import youtube_gemini


class YoutubeGeminiTests(unittest.TestCase):
    def client_factory(self, respond):
        sdk_client = genai.Client

        def make_client(*, api_key, http_options):
            return sdk_client(api_key=api_key, http_options=types.HttpOptions(
                timeout=http_options.timeout, retry_options=http_options.retry_options,
                client_args={"transport": httpx.MockTransport(respond)},
            ))

        return make_client

    def test_transient_server_failure_uses_fallback_with_the_same_clip_and_schema(self):
        for status in (500, 502, 503, 504):
            with self.subTest(status=status):
                calls = []

                def respond(request):
                    calls.append((request.url.path, json.loads(request.content)))
                    if len(calls) == 1:
                        return httpx.Response(status, json={"error": {
                            "code": status, "status": "UNAVAILABLE", "message": "High demand",
                        }})
                    return httpx.Response(200, json={"candidates": [{
                        "content": {"role": "model", "parts": [{"text": json.dumps({"cues": [{
                            "start": "00:25.123", "end": "00:28.002",
                            "text_ja": "こんにちは。", "translation_vi": "Xin chào.",
                        }]})}]}, "finishReason": "STOP",
                    }]})

                with patch.dict("os.environ", GEMINI_API_KEY="test-key",
                                GEMINI_YOUTUBE_MODEL="gemini-primary",
                                GEMINI_YOUTUBE_FALLBACK_MODEL="gemini-backup"), patch.object(
                    genai, "Client", side_effect=self.client_factory(respond),
                ), self.assertLogs(youtube_gemini.logger, level="WARNING"):
                    result = youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
                self.assertEqual(result.cues[0].translation_vi, "Xin chào.")
                self.assertEqual(len(calls), 2)
                self.assertIn("gemini-primary:generateContent", calls[0][0])
                self.assertIn("gemini-backup:generateContent", calls[1][0])
                self.assertEqual(calls[0][1], calls[1][1])

    def test_exhausted_fallback_is_bounded_and_duplicate_models_are_not_retried(self):
        for fallback, count in [("gemini-backup", 2), ("models/gemini-primary", 1), ("", 1)]:
            with self.subTest(fallback=fallback):
                calls = []

                def respond(request):
                    calls.append(request.url.path)
                    return httpx.Response(503, json={"error": {
                        "code": 503, "status": "UNAVAILABLE", "message": "High demand",
                    }})

                with patch.dict("os.environ", GEMINI_API_KEY="test-key",
                                GEMINI_YOUTUBE_MODEL="gemini-primary",
                                GEMINI_YOUTUBE_FALLBACK_MODEL=fallback), patch.object(
                    genai, "Client", side_effect=self.client_factory(respond),
                ), self.assertLogs(youtube_gemini.logger, level="WARNING"):
                    with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                        youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
                self.assertEqual(failed.exception.status, 503)
                self.assertIn("quá tải", str(failed.exception))
                self.assertEqual(len(calls), count)

    def test_billing_auth_input_and_quota_errors_do_not_fall_back(self):
        for upstream, expected in [(400, 422), (401, 503), (402, 503), (403, 503), (429, 429)]:
            with self.subTest(upstream=upstream):
                calls = []

                def respond(request):
                    calls.append(request.url.path)
                    return httpx.Response(upstream, json={"error": {
                        "code": upstream, "status": "REQUEST_FAILED", "message": "Do not retry",
                    }})

                with patch.dict("os.environ", GEMINI_API_KEY="test-key",
                                GEMINI_YOUTUBE_MODEL="gemini-primary",
                                GEMINI_YOUTUBE_FALLBACK_MODEL="gemini-backup"), patch.object(
                    genai, "Client", side_effect=self.client_factory(respond),
                ), self.assertLogs(youtube_gemini.logger, level="WARNING"):
                    with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                        youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
                self.assertEqual(failed.exception.status, expected)
                self.assertEqual(len(calls), 1)

    def test_timeout_uses_only_one_fallback_and_reports_gateway_timeout(self):
        calls = []

        def respond(request):
            calls.append(request.url.path)
            raise httpx.ReadTimeout("Timed out", request=request)

        with patch.dict("os.environ", GEMINI_API_KEY="test-key",
                        GEMINI_YOUTUBE_MODEL="gemini-primary",
                        GEMINI_YOUTUBE_FALLBACK_MODEL="gemini-backup"), patch.object(
            genai, "Client", side_effect=self.client_factory(respond),
        ), self.assertLogs(youtube_gemini.logger, level="WARNING"):
            with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
        self.assertEqual(failed.exception.status, 504)
        self.assertEqual(len(calls), 2)

    def test_depleted_prepay_balance_is_reported_without_retrying_or_leaking_secrets(self):
        sdk_client = genai.Client
        requests = []
        secret = "test-private-api-key"

        def respond(request):
            requests.append(request)
            return httpx.Response(402, json={"error": {
                "code": 402, "status": "RESOURCE_EXHAUSTED",
                "message": f"Your prepayment credits are depleted. key={secret}",
            }})

        def make_client(*, api_key, http_options):
            return sdk_client(api_key=api_key, http_options=types.HttpOptions(
                timeout=http_options.timeout, retry_options=http_options.retry_options,
                client_args={"transport": httpx.MockTransport(respond)},
            ))

        with patch.dict("os.environ", GEMINI_API_KEY=secret), patch.object(
            genai, "Client", side_effect=make_client,
        ), self.assertLogs(youtube_gemini.logger, level="WARNING") as logs:
            with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)

        self.assertEqual(failed.exception.status, 503)
        self.assertIn("hết số dư", str(failed.exception))
        self.assertIn("SRT/VTT", str(failed.exception))
        self.assertEqual(len(requests), 1)
        self.assertIn("upstream_code=402", " ".join(logs.output))
        self.assertNotIn(secret, str(failed.exception) + " ".join(logs.output))

    def test_sends_the_youtube_uri_as_clipped_video_and_requires_bilingual_cues(self):
        sdk_client = genai.Client
        cue = {"start": "00:25.123", "end": "00:28.002", "text_ja": "こんにちは。", "translation_vi": "Xin chào."}
        reply = {"cues": [cue]}

        def respond(request):
            payload = json.loads(request.content)
            video, prompt = payload["contents"][0]["parts"]
            self.assertEqual(
                video["fileData"].get("fileUri", video["fileData"].get("file_uri")),
                "https://www.youtube.com/watch?v=9FTKDAXKpKY",
            )
            metadata = video["videoMetadata"]
            self.assertEqual(metadata.get("startOffset", metadata.get("start_offset")), "24.011s")
            self.assertEqual(metadata.get("endOffset", metadata.get("end_offset")), "36.789s")
            self.assertIn("absolute timestamps", prompt["text"])
            self.assertEqual(payload["generationConfig"]["responseMimeType"], "application/json")
            return httpx.Response(200, json={"candidates": [{
                "content": {"role": "model", "parts": [{"text": json.dumps(reply)}]},
                "finishReason": "STOP",
            }]})

        def make_client(*, api_key, http_options):
            return sdk_client(api_key=api_key, http_options=types.HttpOptions(
                timeout=http_options.timeout, retry_options=http_options.retry_options,
                client_args={"transport": httpx.MockTransport(respond)},
            ))

        with patch.dict("os.environ", GEMINI_API_KEY="test-key"), patch.object(
            genai, "Client", side_effect=make_client,
        ):
            result = youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
            self.assertEqual(result.cues[0].translation_vi, "Xin chào.")
            self.assertEqual((result.cues[0].start_ms, result.cues[0].end_ms), (25123, 28002))
            for bad in ({"text_ja": "こんにちは。"}, {**cue, "start": "101030"}):
                reply["cues"] = [bad]
                with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                    youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
                self.assertEqual(failed.exception.status, 502)

    def test_times_after_the_first_minute_and_hour_are_read_as_clock_times(self):
        for clock, milliseconds in [
            ("00:07.320", 7_320), ("01:01.030", 61_030), ("01:40", 100_000),
            ("02:05.5", 125_500), ("01:02:03.004", 3_723_004), ("75:00.000", 4_500_000),
        ]:
            self.assertEqual(youtube_gemini._milliseconds(clock), milliseconds, clock)
        for milliseconds in (0, 61_030, 3_723_004):
            self.assertEqual(
                youtube_gemini._milliseconds(youtube_gemini._clock(milliseconds)), milliseconds)
