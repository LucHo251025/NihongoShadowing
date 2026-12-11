import io
import os
import wave
from threading import Event

from .youtube_subtitles import MAX_PRACTICE_MS


SAMPLE_RATE = 16000
# The recorder may capture setup/buffering time in addition to the clip.
MAX_RECORDING_SECONDS = MAX_PRACTICE_MS // 1000 + 45
MAX_AUDIO_BYTES = MAX_RECORDING_SECONDS * SAMPLE_RATE * 2 + 44


def read_recording(audio: bytes) -> tuple[bytes, float]:
    try:
        with wave.open(io.BytesIO(audio), "rb") as wav:
            if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) != (1, 2, SAMPLE_RATE):
                raise ValueError("Bản thu cần ở định dạng WAV mono 16 kHz.")
            frames = wav.getnframes()
            if frames > MAX_RECORDING_SECONDS * SAMPLE_RATE:
                raise ValueError("Bản thu vượt quá thời lượng cho phép.")
            pcm = wav.readframes(frames)
    except (EOFError, wave.Error) as error:
        raise ValueError("Không đọc được file WAV của bản thu.") from error
    if not pcm or len(pcm) != frames * 2:
        raise ValueError("Bản thu rỗng hoặc chưa hoàn chỉnh.")
    return pcm, frames / SAMPLE_RATE


def recognize_japanese(pcm: bytes, duration: float, key: str) -> str:
    import azure.cognitiveservices.speech as speechsdk

    config = speechsdk.SpeechConfig(
        subscription=key, region=os.getenv("AZURE_SPEECH_REGION", "eastasia")
    )
    config.speech_recognition_language = "ja-JP"
    stream_format = speechsdk.audio.AudioStreamFormat(
        samples_per_second=SAMPLE_RATE, bits_per_sample=16, channels=1
    )
    stream = speechsdk.audio.PushAudioInputStream(stream_format)
    recognizer = speechsdk.SpeechRecognizer(
        speech_config=config, audio_config=speechsdk.audio.AudioConfig(stream=stream)
    )
    completed = Event()
    service_error = Event()
    phrases = []

    def on_recognized(event):
        if event.result.reason == speechsdk.ResultReason.RecognizedSpeech:
            phrases.append(event.result.text)

    def on_cancelled(event):
        if event.cancellation_details.reason != speechsdk.CancellationReason.EndOfStream:
            service_error.set()
        completed.set()

    recognizer.recognized.connect(on_recognized)
    recognizer.canceled.connect(on_cancelled)
    recognizer.session_stopped.connect(lambda _: completed.set())
    try:
        try:
            recognizer.start_continuous_recognition_async().get()
            stream.write(pcm)
        finally:
            stream.close()
        if not completed.wait(duration + 25):
            raise RuntimeError("Japanese speech recognition did not complete")
    finally:
        recognizer.stop_continuous_recognition_async().get()
    if service_error.is_set():
        raise RuntimeError("Japanese speech recognition was canceled")
    return " ".join(phrases).strip()
