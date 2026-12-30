import os
import re
import base64
import tempfile
import io
import logging
import wave
import unicodedata
import httpx
import json as _json
from enum import Enum
from dataclasses import dataclass, field
from typing import List, Optional
from fastapi import APIRouter, Depends, File, UploadFile, Form, HTTPException
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool
from ..database import get_db
from ..services import flashcard_speech
from ..services.japanese_reading import _jp_mora_split, _kanji_to_hira
from ..services.shadowing_marks import marks_from_assessment, wrong_words
from ..services.youtube_check_marks import TextMark, compare_reading
from ..services.ai_limits import ai_turn
from ..services.firebase_auth import require_firebase_owner, require_learner
from ..services.pronunciation import save_attempt
from difflib import SequenceMatcher


# Scoring is billed per use, so only signed-in learners may ask for it.
router = APIRouter(
    prefix="/evaluate",
    tags=["AI Speech Evaluation"],
    dependencies=[Depends(require_learner)],
)
logger = logging.getLogger(__name__)




AZURE_SPEECH_KEY    = os.getenv("AZURE_SPEECH_KEY", "")
AZURE_SPEECH_REGION = os.getenv("AZURE_SPEECH_REGION", "eastasia")




GOOGLE_API_KEY = os.getenv("GOOGLE_API_KEY", "")






GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "") or GOOGLE_API_KEY


_raw_keys = os.getenv("GEMINI_API_KEYS", "")
_GEMINI_KEY_POOL: list[str] = [k.strip() for k in _raw_keys.split(",") if k.strip()]
if GEMINI_API_KEY and GEMINI_API_KEY not in _GEMINI_KEY_POOL:
    _GEMINI_KEY_POOL.insert(0, GEMINI_API_KEY)

_key_index = 0

def _next_gemini_key() -> str:
    """Trả về key tiếp theo theo vòng tròn. Thread-safe cho single-process."""
    global _key_index
    if not _GEMINI_KEY_POOL:
        return GEMINI_API_KEY
    key = _GEMINI_KEY_POOL[_key_index % len(_GEMINI_KEY_POOL)]
    _key_index += 1
    return key



_JP_PITCH_PARTICLES = {"は", "が", "を", "に", "で", "と", "も", "の", "へ", "から", "まで", "より", "ね", "よ", "か"}





class ErrorType(str, Enum):
    PRONUNCIATION = "pronunciation"
    PROSODY       = "prosody"
    RHYTHM        = "rhythm"
    PITCH_ACCENT  = "pitch_accent"

class ActionType(str, Enum):
    SHOW_HAN_VIET_MODE  = "show_han_viet_mode"
    OPEN_VOCABULARY     = "open_vocabulary"
    ACTIVATE_SLOW_MODE  = "activate_slow_mode"
    SHOW_PITCH_GUIDE    = "show_pitch_guide"
    CELEBRATE           = "celebrate"
    RETRY               = "retry"

@dataclass
class ActionPlan:
    message: str
    action: ActionType
    target_word: Optional[str] = None
    severity: int = 1

    def to_dict(self) -> dict:
        return {
            "message": self.message,
            "action": self.action.value,
            "target_word": self.target_word,
            "severity": self.severity,
        }


class RecommendationEngine:
    """
    Phân tích kết quả shadowing và đưa ra Action Plan cá nhân hóa.
    Input : accuracy, fluency, prosody, mispronounced_words, error_types
    Output: ActionPlan với message tiếng Việt + action type cho Flutter xử lý
    """



    _SINO_JAPANESE_PATTERNS = [
        "学", "語", "音", "字", "校", "会", "社", "国", "人", "文",
        "生", "先", "大", "小", "中", "高", "新", "本", "日", "年",
        "力", "気", "電", "水", "火", "金", "木", "土", "花", "山",
        "農", "業", "市", "府", "県", "区", "町", "村", "道", "京",
    ]


    _PITCH_ACCENT_CHARS = ["っ", "ッ", "ん", "ン", "ー", "〜"]

    def _has_sino_japanese_error(self, words: List[str]) -> bool:
        """Kiểm tra từ sai có chứa Kanji Hán-Việt phổ biến không."""
        for w in words:
            for kanji in self._SINO_JAPANESE_PATTERNS:
                if kanji in w:
                    return True
        return False

    def _has_pitch_accent_error(self, words: List[str], error_types: dict) -> bool:
        """Kiểm tra có lỗi trường âm/xúc âm đặc trưng không."""
        if error_types.get("pitch_accent"):
            return True
        for w in words:
            for ch in self._PITCH_ACCENT_CHARS:
                if ch in w:
                    return True
        return False

    def analyze(
        self,
        accuracy: int,
        fluency: int,
        prosody: int,
        mispronounced_words: List[str],
        error_types: dict,
        sentence_length: int = 0,
    ) -> ActionPlan:
        """
        Trả về ActionPlan phù hợp nhất dựa trên kết quả phân tích.
        Thứ tự ưu tiên: điểm quá thấp → lỗi Hán-Việt → câu dài khó → pitch-accent → prosody → celebrate
        """

        if accuracy < 50:
            return ActionPlan(
                message=(
                    "Đừng nản lòng! Điểm phát âm của bạn chưa đạt ngưỡng Pass. "
                    "Hãy thử dùng chế độ 'Hiện Hán-Việt' để làm điểm tựa nhớ âm nhé! 🌸"
                ),
                action=ActionType.SHOW_HAN_VIET_MODE,
                severity=3,
            )


        if mispronounced_words and self._has_sino_japanese_error(mispronounced_words):
            word = mispronounced_words[0]
            return ActionPlan(
                message=(
                    f"Bạn có vẻ chưa chắc âm Hán-Việt của từ 「{word}」. "
                    "Nhấn vào đây để vào kho từ vựng ôn lại nhé!"
                ),
                action=ActionType.OPEN_VOCABULARY,
                target_word=word,
                severity=2,
            )


        if fluency < 65 and sentence_length > 20:
            return ActionPlan(
                message=(
                    "Phản xạ câu dài của bạn chưa tốt. "
                    "Hãy thử lại với tốc độ 0.75x để luyện nhịp nhé! ⏱️"
                ),
                action=ActionType.ACTIVATE_SLOW_MODE,
                severity=2,
            )


        if self._has_pitch_accent_error(mispronounced_words, error_types):
            bad_word = (error_types.get("pitch_accent") or mispronounced_words or [""])[0]
            return ActionPlan(
                message=(
                    f"Âm đặc biệt 「{bad_word}」 (っ/ん/ー) bạn phát âm chưa chuẩn. "
                    "Đây là điểm khó nhất với người Việt! Xem hướng dẫn pitch-accent nhé 🎵"
                ),
                action=ActionType.SHOW_PITCH_GUIDE,
                target_word=bad_word or None,
                severity=2,
            )


        if prosody < 60:
            return ActionPlan(
                message=(
                    "Ngữ điệu (Pitch-accent) của bạn chưa khớp mẫu. "
                    "Hãy nghe lại bản gốc 0.75x và chú ý âm lên/xuống của người Nhật bản ngữ! 🎧"
                ),
                action=ActionType.ACTIVATE_SLOW_MODE,
                severity=2,
            )


        if accuracy >= 85 and fluency >= 75:
            return ActionPlan(
                message=(
                    "Tuyệt vời! 🌟 Phát âm và nhịp điệu của bạn rất gần chuẩn bản ngữ. "
                    "Tiếp tục luyện tập để đạt đến mức tự nhiên nhé!"
                ),
                action=ActionType.CELEBRATE,
                severity=0,
            )


        return ActionPlan(
            message="Khá tốt! Hãy luyện thêm để đồng bộ nhịp điệu và ngữ điệu với mẫu. 💪",
            action=ActionType.CELEBRATE,
            severity=1,
        )



_recommendation_engine = RecommendationEngine()





def _trim_silence(audio_bytes: bytes) -> bytes:
    """Chuyen doi moi dinh dang nen (OGG/WEBM/M4A) sang WAV LINEAR16 16kHz Mono bang ffmpeg.
    Khong dung pydub vi audioop bi xoa tu Python 3.13+."""
    import subprocess
    import tempfile
    import os
    try:
        with tempfile.NamedTemporaryFile(suffix='.webm', delete=False) as tmp_in:
            tmp_in.write(audio_bytes)
            tmp_in_path = tmp_in.name
        tmp_out_path = tmp_in_path + '.wav'
        try:
            result = subprocess.run(
                ['ffmpeg', '-y', '-i', tmp_in_path,
                 '-ac', '1', '-ar', '16000', '-acodec', 'pcm_s16le',
                 tmp_out_path],
                capture_output=True, timeout=30,
            )
            if result.returncode == 0 and os.path.exists(tmp_out_path):
                with open(tmp_out_path, 'rb') as f:
                    wav_bytes = f.read()
                in_sz = len(audio_bytes)
                out_sz = len(wav_bytes)
                print(f"[AudioConvert] ffmpeg OK: {in_sz} bytes -> WAV {out_sz} bytes.")
                return wav_bytes
            else:
                err = result.stderr.decode(errors='replace')
                rc = result.returncode
                print(f"[AudioConvert] ffmpeg failed (rc={rc}): {err}")
                return audio_bytes
        finally:
            for p in [tmp_in_path, tmp_out_path]:
                try:
                    os.unlink(p)
                except OSError:
                    pass
    except FileNotFoundError:
        print("[AudioConvert] ffmpeg not found in PATH -- tra ve audio goc.")
        return audio_bytes
    except Exception as e:
        print(f"[AudioConvert] Failed: {e}")
        return audio_bytes






def _mora_accuracy(expected: str, recognized: str) -> int:
    """
    Tính độ chính xác theo mora-level (phù hợp tiếng Nhật hơn character-level).
    """
    exp_moras = _jp_mora_split(expected)
    rec_moras = _jp_mora_split(recognized)
    if not exp_moras:
        return 0
    ratio = SequenceMatcher(None, exp_moras, rec_moras).ratio()
    return int(ratio * 100)


def _pitch_particle_coverage(expected: str, recognized: str) -> float:
    """
    Kiểm tra xem các trợ từ pitch-accent (は, が, を, ...) trong câu gốc
    có xuất hiện trong câu được nhận dạng không.
    Trả về tỉ lệ 0.0–1.0.
    """
    exp_particles = [ch for ch in expected if ch in _JP_PITCH_PARTICLES]
    if not exp_particles:
        return 1.0
    matched = sum(1 for ch in exp_particles if ch in recognized)
    return matched / len(exp_particles)






def _compute_scores(expected: str, recognized: str) -> tuple[int, int, int]:
    """
    Tính (accuracy, fluency, prosody) từ text expected vs recognized.

    - accuracy : dựa trên mora-level similarity (chính xác nhất cho tiếng Nhật)
    - fluency  : tỉ lệ mora khớp + guard cho câu ngắn (tránh điểm nhiễu)
    - prosody  : kết hợp độ dài tương đối + độ phủ trợ từ pitch-accent
    """

    accuracy = _mora_accuracy(expected, recognized)


    exp_moras = _jp_mora_split(expected)
    rec_moras = _jp_mora_split(recognized)
    fluency_ratio = SequenceMatcher(None, exp_moras, rec_moras).ratio()
    fluency = min(int(fluency_ratio * 100), 100)


    pitch_cov   = _pitch_particle_coverage(expected, recognized)
    mora_ratio  = min(len(rec_moras), len(exp_moras)) / max(len(exp_moras), 1)
    prosody     = min(int((mora_ratio * 0.5 + pitch_cov * 0.5) * accuracy * 0.95), 100)




    is_short = len(expected.strip()) < 15
    if is_short:
        if accuracy >= 90:
            fluency  = max(fluency, 75)
        elif accuracy >= 75:
            fluency  = max(fluency, 50)

        prosody = min(int(accuracy * 0.85 + fluency * 0.10), 100)

    return accuracy, fluency, prosody


def _build_tip(accuracy: int, fluency: int, prosody: int, error_word: str,
               mode: str = "normal") -> str:
    if mode == "shadowing" and accuracy < 50:
        return "Bạn đọc thiếu hoặc khác nhiều so với câu mẫu. Nghe lại mẫu, đọc từng đoạn ngắn rồi ghép thành cả câu."
    if accuracy < 40:
        return "Điểm phát âm quá thấp. Lắng nghe lại mẫu, chú ý khẩu hình và vị trí lưỡi khi phát âm tiếng Nhật."

    if mode == "shadowing":
        if error_word:
            return f"Phần bôi đỏ 「{error_word}」 chưa đúng với câu mẫu. Nghe lại mẫu ở 0.75x rồi đọc lại riêng phần đó."
        if prosody < 65:
            return (
                "Ngữ điệu còn chưa tự nhiên. Nghe lại mẫu và bắt chước chỗ giọng lên, giọng xuống."
            )
        if fluency < 65:
            return "Bạn còn ngắt quãng nhiều. Đọc chậm lại và nói liền mạch, không dừng giữa một từ."
        if accuracy >= 85 and fluency >= 80 and prosody >= 75:
            return "Xuất sắc! Bạn đọc đúng cả câu, trôi chảy và ngữ điệu tự nhiên."
        return "Khá tốt! Đọc thêm vài lần cho rõ và đều hơn."


    if prosody < 60:
        return "Ngữ điệu (Prosody) chưa đạt. Tiếng Nhật là ngôn ngữ Pitch-accent — lên/xuống giọng đúng ở trợ từ は・が・を."
    if fluency < 60:
        return "Độ trôi chảy (Fluency) thấp. Ngắt sau trợ từ, không ngắt giữa từ ghép."
    if accuracy < 80 and error_word:
        return f"Phần bị bôi đỏ «{error_word}» chưa chuẩn. Thử nghe chậm 0.5x và bắt chước từng âm tiết."
    if accuracy >= 90 and fluency >= 80:
        return "Xuất sắc! Ngữ điệu, nhịp ngắt và phát âm rất chuẩn. Tiếp tục luyện để đạt chuẩn bản ngữ!"
    return "Khá tốt! Luyện thêm nhấn âm và ngắt nghỉ để tăng Fluency!"






async def _ai_generate_tip(
    expected_text: str, romaji: str, words: list[str], fallback_tip: str
) -> str:
    """How to read the words that went wrong.

    The model never hears the recording, so it is told only which words were
    wrong and must not guess how the learner sounded.
    """
    if not words or not GEMINI_API_KEY:
        return fallback_tip
    prompt = (
        "Bạn là giáo viên tiếng Nhật, đang hướng dẫn một học viên người Việt.\n"
        f"Câu mẫu: {expected_text}\n"
        + (f"Romaji chuẩn của câu mẫu: {romaji}\n" if romaji else "")
        + f"Phần học viên đọc sai hoặc bỏ sót: {', '.join(words)}\n"
        f"Cách đọc của phần đó: {', '.join(_kanji_to_hira(word) for word in words)}\n\n"
        "Viết lời hướng dẫn đọc đúng phần đó: ghi lại cách đọc ở trên bằng Hiragana và Romaji, "
        "rồi nêu một mẹo ngắn để đọc đúng.\n"
        "Trợ từ は đọc là wa, へ đọc là e, を đọc là o.\n"
        "Bạn KHÔNG nghe được bản thu. Không đoán học viên đã đọc thành gì, "
        "không nhận xét ngữ điệu, cao độ, tốc độ hay điểm số.\n"
        "Xưng 'bạn', viết tiếng Việt, không markdown, không lời chào, tối đa 50 từ."
    )
    result = await _gemini_post(prompt)
    return result.get("_text", "").strip() or fallback_tip


# Seconds to wait for each model; they are tried in this order.
_GEMINI_MODELS = {
    "gemini-3.5-flash-lite": 12,
    "gemini-2.5-flash": 20,
}


async def _gemini_post(prompt: str) -> dict:
    """
    Gọi Gemini API với fallback model + key rotation nếu bị 429 quota.
    Trả về parsed JSON hoặc {} nếu thất bại.
    """
    if not _GEMINI_KEY_POOL and not GEMINI_API_KEY:
        return {}

    payload = {"contents": [{"parts": [{"text": prompt}]}]}

    for model, model_timeout in _GEMINI_MODELS.items():

        tried_keys: set = set()
        for _ in range(max(len(_GEMINI_KEY_POOL), 1)):
            api_key = _next_gemini_key()
            if api_key in tried_keys:
                continue
            tried_keys.add(api_key)

            url = (
                "https://generativelanguage.googleapis.com/v1beta/models/"
                f"{model}:generateContent?key={api_key}"
            )
            try:
                async with httpx.AsyncClient(timeout=model_timeout) as client:
                    resp = await client.post(url, json=payload)

                if resp.status_code == 429:
                    print(f"[Gemini] {model} key=...{api_key[-6:]} quota exceeded, trying next...")
                    continue

                if resp.status_code == 200:
                    data = resp.json()
                    text = (
                        data.get("candidates", [{}])[0]
                        .get("content", {})
                        .get("parts", [{}])[0]
                        .get("text", "")
                        .strip()
                    )

                    text = re.sub(r"^```(?:json)?\s*", "", text, flags=re.MULTILINE)
                    text = re.sub(r"\s*```$", "", text, flags=re.MULTILINE)
                    text = text.strip()
                    match = re.search(r"\{.*\}", text, re.DOTALL)
                    if match:
                        return _json.loads(match.group())
                    return {"_text": text}

                print(f"[Gemini] {model} HTTP {resp.status_code}")
            except httpx.ReadTimeout:
                print(f"[Gemini] {model} ReadTimeout after {model_timeout}s, trying next model...")
            except Exception as e:
                print(f"[Gemini] {model} error: {repr(e)}")

    return {}



async def _google_stt(audio_bytes: bytes, audio_filename: str, *, short_sample=False) -> tuple[str, int]:
    """
    Gửi audio bytes lên Google Speech-to-Text REST API.
    Trả về (transcript, measured_pauses).
    """
    audio_b64 = base64.b64encode(audio_bytes).decode("utf-8")

    config = {
        "languageCode": "ja-JP",
        "alternativeLanguageCodes": [],
        "enableAutomaticPunctuation": True,
        "enableWordTimeOffsets": True,
        "model": "latest_short" if short_sample else "latest_long",
    }

    filename = (audio_filename or "").lower()
    if audio_bytes.startswith(b"RIFF") and audio_bytes[8:12] == b"WAVE":
        config["encoding"] = "LINEAR16"
        config["sampleRateHertz"] = 16000
        config["audioChannelCount"] = 1
    elif audio_bytes.startswith(b"\x1a\x45\xdf\xa3") or filename.endswith(".webm"):
        config["encoding"] = "WEBM_OPUS"



        config["audioChannelCount"] = 2
    elif audio_bytes.startswith(b"OggS") or filename.endswith(".ogg") or filename.endswith(".opus"):
        config["encoding"] = "OGG_OPUS"
    else:
        config["encoding"] = "ENCODING_UNSPECIFIED"


    print(f"[Google STT] config={config}")

    payload = {
        "config": config,
        "audio": {"content": audio_b64},
    }

    url = "https://speech.googleapis.com/v1/speech:recognize"
    params = {"key": GOOGLE_API_KEY} if GOOGLE_API_KEY else {}

    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.post(url, json=payload, params=params)

    if resp.status_code == 200:
        data = resp.json()
        results = data.get("results", [])
        if results:
            alt = results[0]["alternatives"][0]
            transcript = alt.get("transcript", "").strip()
            words = alt.get("words", [])


            measured_pauses = 0
            for i in range(len(words) - 1):
                try:
                    end_str = words[i].get("endTime", "0s").replace("s", "")
                    next_start_str = words[i+1].get("startTime", "0s").replace("s", "")
                    if float(next_start_str) - float(end_str) >= 0.4:
                        measured_pauses += 1
                except:
                    pass
            return transcript, measured_pauses
        return "", 0
    else:
        if short_sample:
            resp.raise_for_status()
        print(f"[Google STT] HTTP {resp.status_code}: {resp.text[:300]}")
        return "", 0






def _azure_recognize_wav(audio: bytes, speech_config, assessment):
    """Run one Azure recognition over WAV bytes, then delete the temp file.

    On Windows the Speech SDK keeps the file open until the recognizer is
    released, so the recognizer must be dropped before the file is removed.
    """
    import azure.cognitiveservices.speech as speechsdk

    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as file:
        path = file.name
        file.write(audio)
    audio_config = recognizer = None
    try:
        audio_config = speechsdk.audio.AudioConfig(filename=path)
        recognizer = speechsdk.SpeechRecognizer(
            speech_config=speech_config, audio_config=audio_config
        )
        assessment.apply_to(recognizer)
        return recognizer.recognize_once_async().get()
    finally:
        del recognizer, audio_config
        os.unlink(path)


def _assess_flashcard_with_azure(audio: bytes, reference: str):
    import azure.cognitiveservices.speech as speechsdk

    config = speechsdk.SpeechConfig(subscription=AZURE_SPEECH_KEY, region=AZURE_SPEECH_REGION)
    config.speech_recognition_language = 'ja-JP'
    assessment = speechsdk.PronunciationAssessmentConfig(
        reference_text=reference,
        grading_system=speechsdk.PronunciationAssessmentGradingSystem.HundredMark,
        granularity=speechsdk.PronunciationAssessmentGranularity.Word,
        enable_miscue=True,
    )
    result = _azure_recognize_wav(audio, config, assessment)
    if result.reason == speechsdk.ResultReason.NoMatch:
        return None
    if result.reason != speechsdk.ResultReason.RecognizedSpeech:
        raise RuntimeError('Speech assessment did not complete')
    score = speechsdk.PronunciationAssessmentResult(result).accuracy_score
    return round(score), result.text


@router.get('/flashcard/capabilities')
def flashcard_capabilities():
    return {'server_assessment': bool(AZURE_SPEECH_KEY or GOOGLE_API_KEY or flashcard_speech.available())}


def _flashcard_reading(text):
    text = _kanji_to_hira(unicodedata.normalize('NFKC', text))
    return re.sub(r'[\s。、！？!?.,・]', '', text)


@router.post('/flashcard')
async def evaluate_flashcard(
    audio: UploadFile = File(...),
    word: str = Form(..., min_length=1, max_length=100),
    reading: str = Form('', max_length=100),
    learner: str = Depends(require_learner),
    db: Session = Depends(get_db),
):
    word = word.strip()
    if not word:
        raise HTTPException(422, 'Thiếu từ cần luyện.')
    reference = reading.strip()
    if not re.fullmatch(r'[ぁ-ゖァ-ヺー]+', reference):
        reference = word
    raw = await audio.read(512_001)
    if len(raw) > 512_000:
        raise HTTPException(413, 'Bản thu quá lớn.')
    try:
        with wave.open(io.BytesIO(raw), 'rb') as clip:
            if (clip.getnchannels(), clip.getsampwidth(), clip.getframerate()) != (1, 2, 16000):
                raise ValueError('Unexpected audio format')
            frames = clip.getnframes()
            if len(clip.readframes(frames)) != frames * 2:
                raise ValueError('Incomplete audio')
    except (wave.Error, EOFError, ValueError):
        raise HTTPException(422, 'Cần bản thu WAV mono 16 kHz.') from None
    if not 3200 <= frames <= 160000:
        raise HTTPException(422, 'Hãy thu một từ trong khoảng 0,2 đến 10 giây.')
    with ai_turn(db, learner, 'speech'):
        return await _assess_flashcard(raw, word, reference)


async def _assess_flashcard(raw: bytes, word: str, reference: str) -> dict:
    if AZURE_SPEECH_KEY:
        try:
            result = await run_in_threadpool(_assess_flashcard_with_azure, raw, reference)
            if result is None:
                return {'status': 'no_speech'}
            score, transcript = result
            # Azure can report silence as recognized speech with only punctuation.
            if not _flashcard_reading(transcript):
                return {'status': 'no_speech'}
            matched = _flashcard_reading(transcript) in {
                _flashcard_reading(word), _flashcard_reading(reference)
            }
            return {'status': 'scored', 'accuracy': score, 'transcript': transcript,
                    'matched': matched, 'source': 'azure'}
        except Exception as exc:
            logger.warning('Flashcard Azure assessment failed: %s', type(exc).__name__)

    if flashcard_speech.available():
        try:
            return await run_in_threadpool(flashcard_speech.assess, raw, reference)
        except Exception as exc:
            logger.warning('Flashcard local assessment failed: %s', type(exc).__name__)

    if GOOGLE_API_KEY:
        try:
            transcript, _ = await _google_stt(raw, 'flashcard.wav', short_sample=True)
            if not _flashcard_reading(transcript or ''):
                return {'status': 'no_speech'}
            matched = _flashcard_reading(transcript) in {
                _flashcard_reading(word), _flashcard_reading(reference)
            }
            return {'status': 'recognition', 'matched': matched, 'transcript': transcript}
        except Exception as exc:
            logger.warning('Flashcard recognition failed: %s', type(exc).__name__)
    raise HTTPException(503, 'Chưa chấm được phát âm. Hãy kiểm tra mô hình AI trên máy chủ và thử lại.')


NO_SPEECH = "Không nghe thấy giọng đọc. Hãy lại gần micro và đọc lại câu này."
NOT_SCORED = "Chưa chấm được bản thu. Hãy thử lại."


@dataclass
class SentenceScore:
    accuracy: int
    fluency: int
    prosody: int
    recognized_text: str
    marks: list[TextMark]


def _assess_sentence_with_azure(raw_audio: bytes, expected_text: str) -> SentenceScore | None:
    """None when nobody spoke. Blocking: run it outside the event loop."""
    import azure.cognitiveservices.speech as speechsdk

    config = speechsdk.SpeechConfig(subscription=AZURE_SPEECH_KEY, region=AZURE_SPEECH_REGION)
    config.speech_recognition_language = "ja-JP"
    assessment = speechsdk.PronunciationAssessmentConfig(
        reference_text=expected_text,
        grading_system=speechsdk.PronunciationAssessmentGradingSystem.HundredMark,
        granularity=speechsdk.PronunciationAssessmentGranularity.Phoneme,
        enable_miscue=True,
    )
    assessment.enable_prosody_assessment()  # prosody_score is None without this
    result = _azure_recognize_wav(_trim_silence(raw_audio), config, assessment)
    if result.reason == speechsdk.ResultReason.NoMatch:
        return None
    if result.reason != speechsdk.ResultReason.RecognizedSpeech:
        raise RuntimeError("Speech assessment did not complete")
    # Azure reports silence as recognized speech with only punctuation.
    if not any(char.isalnum() for char in result.text):
        return None

    scores = speechsdk.PronunciationAssessmentResult(result)
    text_match = _mora_accuracy(expected_text, result.text) / 100
    scale = 0.25 + 0.75 * text_match if text_match < 0.85 else 1
    accuracy = int(scores.accuracy_score * scale)
    fluency = int(scores.fluency_score * scale)
    prosody = int(scores.prosody_score * scale)
    if len(expected_text.strip()) < 15:
        if accuracy >= 90:
            fluency = max(fluency, 75)
        elif accuracy >= 75:
            fluency = max(fluency, 50)
    words = _json.loads(result.json)["NBest"][0].get("Words", [])
    marks = marks_from_assessment(expected_text, words)
    if marks is None:
        comparison = compare_reading(expected_text, result.text)
        marks = comparison.reference if comparison else [TextMark(text=expected_text, correct=False)]
    return SentenceScore(accuracy, fluency, prosody, result.text, marks)


async def _score_sentence(audio: UploadFile | None, expected_text: str) -> SentenceScore:
    raw_audio = await audio.read() if audio else b""
    if not raw_audio:
        raise HTTPException(422, "Máy chủ không nhận được bản thu. Hãy thu lại.")
    if not AZURE_SPEECH_KEY and not GOOGLE_API_KEY:
        raise HTTPException(503, "Máy chủ chưa bật chấm điểm phát âm.")
    try:
        if AZURE_SPEECH_KEY:
            score = await run_in_threadpool(_assess_sentence_with_azure, raw_audio, expected_text)
        else:
            text, _ = await _google_stt(raw_audio, audio.filename or "record.webm")
            comparison = compare_reading(expected_text, text)
            score = comparison and SentenceScore(
                *_compute_scores(expected_text, text), text, comparison.reference
            )
    except Exception as error:
        logger.warning("Sentence assessment failed: %s", type(error).__name__)
        raise HTTPException(503, NOT_SCORED) from None
    if score is None:
        raise HTTPException(422, NO_SPEECH)
    return score


@router.post("/")
async def evaluate_voice(
    audio: UploadFile = File(None),
    expected_text: str = Form(...),
    romaji: str = Form(None),
    learner: str = Depends(require_learner),
    db: Session = Depends(get_db),
):
    """Chấm điểm phát âm chế độ thường (Normal mode)."""
    with ai_turn(db, learner, "speech"):
        score = await _score_sentence(audio, expected_text)
    error_word = next(iter(wrong_words(score.marks)), "")
    return {
        "success": True,
        "accuracy": score.accuracy,
        "fluency": score.fluency,
        "prosody": score.prosody,
        "recognized_text": score.recognized_text,
        "error_word": error_word,
        "tip": _build_tip(score.accuracy, score.fluency, score.prosody, error_word),
    }


@router.post("/shadowing")
async def evaluate_shadowing(
    audio: UploadFile = File(None),
    expected_text: str = Form(...),
    romaji: str = Form(None),
    segment_id: int | None = Form(None),
    learner: str = Depends(require_learner),
    owner: str = Depends(require_firebase_owner),
    db: Session = Depends(get_db),
):
    """Chấm điểm chế độ Shadowing, kèm các phần đọc sai và gợi ý luyện tiếp."""
    with ai_turn(db, learner, "speech"):
        score = await _score_sentence(audio, expected_text)
    words = wrong_words(score.marks)
    try:
        save_attempt(db, owner, segment_id, expected_text,
                     score.accuracy, score.fluency, score.prosody, words)
    except SQLAlchemyError as error:  # the learner still gets the score
        db.rollback()
        logger.warning("Pronunciation attempt not saved: %s", type(error).__name__)
    error_word = words[0] if words else ""
    error_types = {"pronunciation": words, "prosody": [], "pitch_accent": [], "rhythm": []}
    tip = _build_tip(score.accuracy, score.fluency, score.prosody, error_word, mode="shadowing")
    if score.accuracy >= 50:  # below that, single words are not the problem
        tip = await _ai_generate_tip(expected_text, romaji or "", words, tip)
    action_plan = _recommendation_engine.analyze(
        accuracy=score.accuracy,
        fluency=score.fluency,
        prosody=score.prosody,
        mispronounced_words=words,
        error_types=error_types,
        sentence_length=len(expected_text),
    )
    return {
        "success": True,
        "mode": "shadowing",
        "accuracy": score.accuracy,
        "fluency": score.fluency,
        "prosody": score.prosody,
        "recognized_text": score.recognized_text,
        "error_word": error_word,
        "mispronounced_words": words,
        "error_types": error_types,
        "words_analysis": [
            {"text": mark.text, "is_correct": mark.correct} for mark in score.marks
        ],
        "tip": tip,
        "action_plan": action_plan.to_dict(),
    }
