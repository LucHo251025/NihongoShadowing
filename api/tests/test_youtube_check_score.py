import io
import os
import unittest
import wave
from types import SimpleNamespace
from unittest.mock import Mock, patch

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import youtube_check_score
from api.services.youtube_check_speech import recognize_japanese
from api.tests.memory_db import use_memory_db


def wav(sample):
    output = io.BytesIO()
    with wave.open(output, "wb") as audio:
        audio.setparams((1, 2, 16000, 0, "NONE", "not compressed"))
        audio.writeframes(sample * 16000)
    return output.getvalue()


class YoutubeCheckScoreTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(youtube_check_score.router)
        use_memory_db(app, self)
        self.enterContext(patch.object(
            youtube_check_score, "require_youtube_account", return_value="learner"
        ))
        self.client = TestClient(app)
        self.addCleanup(self.client.close)

    def submit(self, audio):
        response = self.client.post(
            "/youtube/check/score",
            data={
                "video_id": "9FTKDAXKpKY",
                "start_ms": 24000,
                "end_ms": 26000,
                "reference_text": "こんにちは。さようなら。",
                "transcript_id": "youtube_demo",
                "transcript_revision": 2,
            },
            files={"audio": ("check.wav", audio, "audio/wav")},
        )
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def test_matches_actual_recognized_utterances(self):
        with patch.dict(os.environ, AZURE_SPEECH_KEY="test"), patch.object(
            youtube_check_score, "recognize_japanese", return_value="こんにちは。 さようなら。"
        ) as recognize:
            matching = self.submit(wav(b"\x10\x02"))
            recognize.assert_called_once_with(b"\x10\x02" * 16000, 1.0, "test")
            recognize.return_value = "おはよう。"
            different = self.submit(wav(b"\x10\x02"))
        self.assertEqual(matching["status"], "scored")
        self.assertEqual(matching["score"], 100)
        self.assertEqual(matching["recognized_text"], "こんにちは。 さようなら。")
        self.assertLess(different["score"], 100)
        self.assertEqual(
            matching["reference_marks"],
            [{"text": "こんにちは。さようなら。", "correct": True}],
        )
        self.assertFalse(all(mark["correct"] for mark in different["reference_marks"]))
        self.assertEqual(
            "".join(mark["text"] for mark in different["recognized_marks"]), "おはよう。"
        )

    def test_no_recognized_speech_and_provider_error_have_no_score(self):
        with patch.dict(os.environ, AZURE_SPEECH_KEY="test"), patch.object(
            youtube_check_score, "recognize_japanese", return_value=""
        ) as recognize:
            no_speech = self.submit(wav(b"\x10\x02"))
            recognize.side_effect = RuntimeError("secret provider details")
            service_error = self.submit(wav(b"\x10\x02"))
        for result in (no_speech, service_error):
            self.assertEqual(result["status"], "not_scored")
            self.assertIsNone(result["score"])
            self.assertNotIn("secret provider details", result["message"])

    def test_invalid_or_silent_recordings_never_call_provider(self):
        with patch.dict(os.environ, AZURE_SPEECH_KEY="test"), patch.object(
            youtube_check_score, "recognize_japanese"
        ) as recognize:
            for audio in (b"invalid", wav(b"\x00\x00")):
                self.assertIsNone(self.submit(audio)["score"])
            recognize.assert_not_called()

    def test_missing_service_configuration_has_no_score(self):
        with patch.dict(os.environ, AZURE_SPEECH_KEY=""):
            result = self.submit(wav(b"\x10\x02"))
        self.assertEqual(result["status"], "not_scored")
        self.assertIsNone(result["score"])

    def test_provider_cancellation_discards_partial_recognition(self):
        import azure.cognitiveservices.speech as speechsdk

        recognizer = Mock()
        stream = Mock()

        def finish_input():
            recognized = recognizer.recognized.connect.call_args.args[0]
            canceled = recognizer.canceled.connect.call_args.args[0]
            recognized(SimpleNamespace(result=SimpleNamespace(
                reason=speechsdk.ResultReason.RecognizedSpeech, text="こんにちは。"
            )))
            canceled(SimpleNamespace(cancellation_details=SimpleNamespace(
                reason=speechsdk.CancellationReason.Error
            )))

        stream.close.side_effect = finish_input
        with patch.object(speechsdk, "SpeechConfig"), patch.object(
            speechsdk.audio, "AudioConfig"
        ), patch.object(speechsdk.audio, "PushAudioInputStream", return_value=stream), patch.object(
            speechsdk, "SpeechRecognizer", return_value=recognizer
        ):
            with self.assertRaisesRegex(RuntimeError, "canceled"):
                recognize_japanese(b"\x10\x02", 1, "test")
        recognizer.stop_continuous_recognition_async.assert_called_once()
