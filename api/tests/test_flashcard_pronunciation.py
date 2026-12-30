import io
import unittest
import wave
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import evaluation
from api.services.firebase_auth import require_learner
from api.tests.memory_db import use_memory_db


class FlashcardPronunciationTests(unittest.TestCase):
    def test_local_alignment_details_match_the_score_errors(self):
        expected = ['d','a','i','d','o','k','o','r','o']
        heard = ['d','a','i','t','o','k','o','r','o']
        distance, corrections = evaluation.flashcard_speech._align_phonemes(expected, heard)
        self.assertEqual(distance, 1)
        self.assertEqual(corrections, [{'kind':'substitution', 'expected':'d',
                                       'heard':'t', 'position':4, 'next_sound':'o'}])
        align = evaluation.flashcard_speech._align_phonemes
        self.assertEqual(align(['k','o','o'], ['k','o'])[1][0]['kind'], 'omission')
        self.assertEqual(align(['h','o'], ['h','o','N'])[1][0]['kind'], 'insertion')
        self.assertEqual(align(expected, expected), (0, []))

    def setUp(self):
        app = FastAPI()
        app.include_router(evaluation.router)
        app.dependency_overrides[require_learner] = lambda: "learner"
        use_memory_db(app, self)
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        buffer = io.BytesIO()
        with wave.open(buffer, 'wb') as audio:
            audio.setparams((1, 2, 16000, 0, 'NONE', 'not compressed'))
            audio.writeframes(bytes(16000))
        self.clip = buffer.getvalue()

    def _submit(self, clip=None):
        return self.client.post(
            '/evaluate/flashcard',
            data={'word': '本', 'reading': 'ほん'},
            files={'audio': ('flashcard.wav', self.clip if clip is None else clip, 'audio/wav')},
        )

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', 'test key')
    @patch.object(evaluation, '_assess_flashcard_with_azure', return_value=(82, '本。'))
    def test_scores_audio_against_card_reading(self, assess):
        response = self._submit()
        self.assertEqual(response.json(), {'status': 'scored', 'accuracy': 82, 'transcript': '本。',
                                          'matched': True, 'source': 'azure'})
        assess.assert_called_once_with(self.clip, 'ほん')
        self.assertEqual(self._submit(b'not audio').status_code, 422)

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', 'test key')
    def test_silence_is_not_scored_as_a_wrong_pronunciation(self):
        for transcript in ('', '。', ' . '):
            with self.subTest(transcript=transcript), patch.object(
                    evaluation, '_assess_flashcard_with_azure', return_value=(0, transcript)):
                self.assertEqual(self._submit().json(), {'status': 'no_speech'})

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', '')
    @patch.object(evaluation, 'GOOGLE_API_KEY', '')
    @patch.object(evaluation.flashcard_speech, 'available', return_value=False)
    def test_missing_provider_returns_unavailable_without_a_fake_score(self, _):
        self.assertEqual(self._submit().status_code, 503)
        self.assertEqual(self.client.get('/evaluate/flashcard/capabilities').json(),
                         {'server_assessment': False})

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', '')
    @patch.object(evaluation, 'GOOGLE_API_KEY', 'test key')
    @patch.object(evaluation.flashcard_speech, 'available', return_value=False)
    @patch.object(evaluation, '_google_stt', return_value=('ホン。', 0))
    def test_transcript_match_does_not_claim_an_acoustic_score(self, recognize, _):
        response = self._submit()
        self.assertEqual(response.json(), {
            'status': 'recognition', 'matched': True, 'transcript': 'ホン。'
        })
        recognize.assert_awaited_once_with(self.clip, 'flashcard.wav', short_sample=True)

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', '')
    @patch.object(evaluation, 'GOOGLE_API_KEY', '')
    @patch.object(evaluation.flashcard_speech, 'available', return_value=True)
    @patch.object(evaluation.flashcard_speech, 'assess', return_value={
        'status': 'scored', 'accuracy': 89, 'matched': False, 'source': 'local_phoneme_ai',
    })
    def test_local_model_returns_score_and_separate_match(self, assess, _):
        self.assertEqual(self._submit().json(), {
            'status': 'scored', 'accuracy': 89, 'matched': False, 'source': 'local_phoneme_ai',
        })
        assess.assert_called_once_with(self.clip, 'ほん')



class AzureTempFileTests(unittest.TestCase):
    def test_temp_wav_is_removed_after_the_recognizer_lets_go(self):
        # The Speech SDK keeps the WAV open until the recognizer is released,
        # and Windows refuses to delete an open file.
        import os
        import types

        import azure.cognitiveservices.speech as speechsdk

        seen = {}

        class FakeAudioConfig:
            def __init__(self, filename):
                seen['path'] = filename
                self.handle = open(filename, 'rb')

            def __del__(self):
                self.handle.close()

        class FakeRecognizer:
            def __init__(self, speech_config, audio_config):
                self.audio_config = audio_config

            def recognize_once_async(self):
                return types.SimpleNamespace(get=lambda: 'result')

        assessment = types.SimpleNamespace(apply_to=lambda recognizer: None)
        with patch.object(speechsdk.audio, 'AudioConfig', FakeAudioConfig), \
                patch.object(speechsdk, 'SpeechRecognizer', FakeRecognizer):
            result = evaluation._azure_recognize_wav(b'RIFF', object(), assessment)
        self.assertEqual(result, 'result')
        self.assertFalse(os.path.exists(seen['path']))
