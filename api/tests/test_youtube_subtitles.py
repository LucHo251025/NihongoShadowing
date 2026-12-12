import unittest

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers.youtube_subtitles import router


class YoutubeSubtitleTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(router)
        self.client = TestClient(app)
        self.addCleanup(self.client.close)

    def upload(self, name, text, start=1000, end=8000):
        return self.client.post(
            "/youtube/transcript",
            data={"video_id": "M7lc1UVf-VE", "start_ms": start, "end_ms": end},
            files={"file": (name, text.encode("utf-8"))},
        )

    def test_srt_keeps_source_milliseconds_and_adds_readings(self):
        response = self.upload(
            "lesson.srt",
            "\ufeff1\r\n00:00:00,500 --> 00:00:02,123\r\n日本語です。\r\n",
        )
        self.assertEqual(response.status_code, 200, response.text)
        data = response.json()
        cue = data["cues"][0]
        self.assertEqual((cue["start_ms"], cue["end_ms"]), (500, 2123))
        self.assertTrue(any(token.get("reading") for token in cue["tokens"]))
        self.assertEqual(data["transcript"]["source"], "uploaded_srt")

    def test_vtt_skips_notes_and_preserves_overlaps(self):
        response = self.upload(
            "lesson.vtt",
            "WEBVTT\n\nNOTE comment\n\nfirst\n00:01.000 --> 00:05.000 line:80%\n"
            "<v Speaker>こんにちは</v>\n\n00:03.000 --> 00:06.000\nさようなら\n",
        )
        self.assertEqual(response.status_code, 200, response.text)
        data = response.json()
        self.assertTrue(data["has_overlaps"])
        self.assertEqual([cue["start_ms"] for cue in data["cues"]], [1000, 3000])
        self.assertEqual(data["cues"][0]["text_ja"], "こんにちは")

    def test_bad_timestamp_identifies_cue(self):
        response = self.upload("bad.srt", "1\n00:00:04,000 --> 00:00:03,000\nはい")
        self.assertEqual(response.status_code, 422)
        self.assertIn("Câu 1", response.json()["detail"])

    def test_range_without_cues_explains_how_to_retry(self):
        response = self.upload(
            "lesson.vtt", "WEBVTT\n\n00:10.000 --> 00:12.000\nはい"
        )
        self.assertEqual(response.status_code, 422)
        self.assertIn("không có lời thoại", response.json()["detail"])
