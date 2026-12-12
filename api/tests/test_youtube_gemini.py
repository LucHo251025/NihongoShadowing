import json
import unittest
from unittest.mock import patch

import httpx
from google import genai
from google.genai import types

from api.services import youtube_gemini


class YoutubeGeminiTests(unittest.TestCase):
    def test_sends_the_youtube_uri_as_clipped_video_and_requires_bilingual_cues(self):
        sdk_client = genai.Client
        cue = {"start_ms": 25123, "end_ms": 28002, "text_ja": "こんにちは。", "translation_vi": "Xin chào."}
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
                timeout=http_options.timeout, client_args={"transport": httpx.MockTransport(respond)}
            ))

        with patch.dict("os.environ", GEMINI_API_KEY="test-key"), patch.object(
            genai, "Client", side_effect=make_client,
        ):
            result = youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
            self.assertEqual(result.cues[0].translation_vi, "Xin chào.")
            reply["cues"] = [{"text_ja": "こんにちは。"}]
            with self.assertRaises(youtube_gemini.YoutubeGenerationError) as failed:
                youtube_gemini.generate_youtube_cues("9FTKDAXKpKY", 24011, 36789)
            self.assertEqual(failed.exception.status, 502)
