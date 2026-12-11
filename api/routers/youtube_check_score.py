from difflib import SequenceMatcher
import os
from typing import Annotated, Literal

from fastapi import APIRouter, File, Form, UploadFile
from pydantic import BaseModel

from .evaluation import _jp_mora_split
from ..services.youtube_check_speech import MAX_AUDIO_BYTES, read_recording, recognize_japanese
from ..services.youtube_subtitles import MAX_PRACTICE_MS


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])


class YoutubeCheckScore(BaseModel):
    status: Literal["scored", "not_scored"]
    score: int | None = None
    recognized_text: str | None = None
    message: str | None = None


def _not_scored(message: str) -> YoutubeCheckScore:
    return YoutubeCheckScore(status="not_scored", message=message)


@router.post("/check/score")
def score_check(
    audio: Annotated[UploadFile, File()],
    reference_text: Annotated[str, Form(min_length=1, max_length=8000)],
    video_id: Annotated[str, Form(pattern=r"^[A-Za-z0-9_-]{11}$")],
    start_ms: Annotated[int, Form(ge=0)],
    end_ms: Annotated[int, Form(gt=0)],
    transcript_id: Annotated[str | None, Form(max_length=128)] = None,
    transcript_revision: Annotated[int | None, Form(ge=1)] = None,
) -> YoutubeCheckScore:
    if not 0 < end_ms - start_ms <= MAX_PRACTICE_MS:
        return _not_scored("Đoạn kiểm tra không hợp lệ.")
    if (transcript_id is None) != (transcript_revision is None):
        return _not_scored("Thông tin phiên bản phụ đề không đầy đủ.")
    if not any(char.isalnum() for char in reference_text):
        return _not_scored("Đoạn kiểm tra thiếu lời thoại.")
    contents = audio.file.read(MAX_AUDIO_BYTES + 1)
    if len(contents) > MAX_AUDIO_BYTES:
        return _not_scored("Bản thu vượt quá dung lượng cho phép.")
    try:
        pcm, duration = read_recording(contents)
    except ValueError as error:
        return _not_scored(str(error))
    if not pcm.strip(b"\x00"):
        return _not_scored("Không nhận diện được lời nói trong bản thu.")
    key = os.getenv("AZURE_SPEECH_KEY", "").strip()
    if not key:
        return _not_scored("Máy chủ chưa cấu hình nhận dạng tiếng Nhật.")
    try:
        recognized = recognize_japanese(pcm, duration, key)
        if not any(char.isalnum() for char in recognized):
            return _not_scored("Không nhận diện được lời nói trong bản thu.")
        expected = _jp_mora_split(reference_text)
        actual = _jp_mora_split(recognized)
        if not expected or not actual:
            return _not_scored("Không đủ lời thoại để đối chiếu.")
        score = round(100 * SequenceMatcher(None, expected, actual, autojunk=False).ratio())
    except Exception:
        return _not_scored("Dịch vụ nhận dạng gặp lỗi. Hãy thử chấm lại.")
    return YoutubeCheckScore(status="scored", score=score, recognized_text=recognized)
