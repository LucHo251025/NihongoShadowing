import io
import unittest
import wave
from unittest.mock import MagicMock, patch

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import evaluation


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

    def test_azure_receives_pcm_stream_without_temporary_files(self):
        import azure.cognitiveservices.speech as speechsdk

        result = MagicMock(reason=speechsdk.ResultReason.RecognizedSpeech, text='本。')
        with patch.object(speechsdk, 'SpeechConfig') as config, \
             patch.object(speechsdk.audio, 'AudioStreamFormat') as stream_format, \
             patch.object(speechsdk.audio, 'PushAudioInputStream') as push_stream, \
             patch.object(speechsdk.audio, 'AudioConfig') as audio_config, \
             patch.object(speechsdk, 'SpeechRecognizer') as recognizer, \
             patch.object(speechsdk, 'PronunciationAssessmentConfig'), \
             patch.object(speechsdk, 'PronunciationAssessmentResult') as assessment, \
             patch.object(evaluation.tempfile, 'NamedTemporaryFile', side_effect=AssertionError('unexpected temporary file')):
            recognizer.return_value.recognize_once.return_value = result
            assessment.return_value.accuracy_score = 82.4
            self.assertEqual(evaluation._assess_flashcard_with_azure(self.clip, 'ほん'), (82, '本。'))
        stream_format.assert_called_once_with(samples_per_second=16000, bits_per_sample=16, channels=1)
        push_stream.return_value.write.assert_called_once_with(bytes(16000))
        push_stream.return_value.close.assert_called_once()
        audio_config.assert_called_once_with(stream=push_stream.return_value)
        self.assertEqual(config.return_value.speech_recognition_language, 'ja-JP')

    @patch.object(evaluation, 'AZURE_SPEECH_KEY', 'test key')
    @patch.object(evaluation, '_assess_flashcard_with_azure', return_value=(82, '本。'))
    def test_scores_audio_against_card_reading(self, assess):
        response = self._submit()
        self.assertEqual(response.json(), {'status': 'scored', 'accuracy': 82, 'transcript': '本。',
                                          'matched': True, 'source': 'azure'})
        assess.assert_called_once_with(self.clip, 'ほん')
        self.assertEqual(self._submit(b'not audio').status_code, 422)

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
