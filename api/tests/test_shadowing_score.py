import json
import unittest
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

import azure.cognitiveservices.speech as speechsdk
from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import evaluation
from api.services.firebase_auth import require_firebase_owner, require_learner
from api.services.shadowing_marks import marks_from_assessment, wrong_words
from api.tests.memory_db import use_memory_db


SENTENCE = "明日は早く起きて、学校へ行きます。"


def words(*items):
    return [
        {"Word": text, "PronunciationAssessment": {"ErrorType": error}} for text, error in items
    ]


RIGHT = words(("明日", "None"), ("は", "None"), ("早く", "None"), ("起き", "None"), ("て", "None"),
              ("学校", "None"), ("へ", "None"), ("行き", "None"), ("ます", "None"))
WRONG_WORD = words(("明日", "None"), ("は", "None"), ("早く", "None"), ("起き", "None"), ("て", "None"),
                   ("明日", "Insertion"), ("行き", "Insertion"), ("学校", "Omission"), ("へ", "None"),
                   ("行き", "None"), ("ます", "None"))


class ShadowingMarksTests(unittest.TestCase):
    def shown(self, sentence, items):
        marks = marks_from_assessment(sentence, items)
        return marks and "".join(m.text if m.correct else f"[{m.text}]" for m in marks)

    def test_marks_what_azure_calls_wrong(self):
        self.assertEqual(self.shown(SENTENCE, RIGHT), SENTENCE)
        self.assertEqual(self.shown(SENTENCE, WRONG_WORD), "明日は早く起きて、[学校]へ行きます。")
        self.assertEqual(
            self.shown("はい、本です。", words(("はい", "None"), ("本", "Mispronunciation"), ("です", "Omission"))),
            "はい、[本です]。",
        )
        self.assertEqual(wrong_words(marks_from_assessment(SENTENCE, WRONG_WORD)), ["学校"])

    def test_words_that_do_not_fit_the_sentence_are_not_used(self):
        self.assertIsNone(self.shown("三時です。", words(("3", "None"), ("時", "None"), ("です", "None"))))
        self.assertIsNone(self.shown("本です。", words(("本", "None"))))
        self.assertIsNone(self.shown("本です。", []))


class ShadowingScoreTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(evaluation.router)
        app.dependency_overrides[require_learner] = lambda: "learner"
        app.dependency_overrides[require_firebase_owner] = lambda: "owner"
        use_memory_db(app, self)
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        for name, value in (("AZURE_SPEECH_KEY", "test"), ("GOOGLE_API_KEY", ""), ("GEMINI_API_KEY", "test")):
            self.replace(name, value)
        self.replace("_trim_silence", lambda audio: audio)
        self.gemini = self.replace("_gemini_post", AsyncMock(return_value={"_text": "Đọc là gakkou."}))

    def replace(self, name, value):
        patcher = patch.object(evaluation, name, value)
        self.addCleanup(patcher.stop)
        return patcher.start()

    def submit(self, items=RIGHT, text=SENTENCE, scores=(94, 99, 87.8), reason=None, audio=b"audio"):
        result = SimpleNamespace(
            reason=reason or speechsdk.ResultReason.RecognizedSpeech,
            text=text, json=json.dumps({"NBest": [{"Words": items}]}),
        )
        scored = SimpleNamespace(accuracy_score=scores[0], fluency_score=scores[1], prosody_score=scores[2])
        with patch.object(evaluation, "_azure_recognize_wav", return_value=result), patch.object(
            speechsdk, "PronunciationAssessmentResult", return_value=scored
        ):
            return self.client.post(
                "/evaluate/shadowing", data={"expected_text": SENTENCE},
                files={"audio": ("a.webm", audio)} if audio else None,
            )

    def test_intonation_does_not_depend_on_commas(self):
        # Azure often leaves out the comma of a correct reading.
        without = self.submit(text=SENTENCE.replace("、", "")).json()
        self.assertEqual(without["prosody"], 87)
        self.assertEqual(self.submit().json()["prosody"], 87)
        self.assertEqual(without["words_analysis"], [{"text": SENTENCE, "is_correct": True}])
        self.assertEqual(without["error_word"], "")
        self.gemini.assert_not_awaited()

    def test_a_wrong_word_is_marked_and_explained(self):
        data = self.submit(WRONG_WORD, "明日は早く起きて、明日行きへ行きます。", (82, 80, 98.5)).json()
        self.assertEqual([w["text"] for w in data["words_analysis"] if not w["is_correct"]], ["学校"])
        self.assertEqual((data["error_word"], data["mispronounced_words"]), ("学校", ["学校"]))
        self.assertLess(data["prosody"], 87)
        self.assertEqual(data["tip"], "Đọc là gakkou.")
        prompt = self.gemini.await_args.args[0]
        self.assertIn("学校", prompt)
        self.assertNotIn("明日行き", prompt)  # Azure's guess, not what was said

    def test_the_tip_still_works_without_gemini(self):
        self.gemini.return_value = {}
        data = self.submit(WRONG_WORD, "明日は早く起きて、明日行きへ行きます。", (82, 80, 98.5)).json()
        self.assertIn("学校", data["tip"])

    def test_a_mostly_wrong_sentence_is_not_explained_word_by_word(self):
        data = self.submit(WRONG_WORD, "すみません。", (30, 40, 50)).json()
        self.assertIn("đọc từng đoạn ngắn", data["tip"])
        self.gemini.assert_not_awaited()

    def test_silence_has_no_score(self):
        for response in (
            self.submit([], ".", (0, 0, None)),
            self.submit(reason=speechsdk.ResultReason.NoMatch),
        ):
            self.assertEqual(response.status_code, 422)
            self.assertIn("Không nghe thấy giọng đọc", response.json()["detail"])

    def test_failures_never_invent_a_score(self):
        canceled = self.submit(reason=speechsdk.ResultReason.Canceled)
        self.assertEqual(canceled.status_code, 503)
        self.assertNotIn("Speech", canceled.json()["detail"])
        self.assertEqual(self.submit(audio=None).status_code, 422)
        with patch.object(evaluation, "AZURE_SPEECH_KEY", ""):
            for path in ("/evaluate/shadowing", "/evaluate/"):
                response = self.client.post(
                    path, data={"expected_text": SENTENCE}, files={"audio": ("a.webm", b"audio")}
                )
                self.assertEqual(response.status_code, 503)


if __name__ == "__main__":
    unittest.main()
