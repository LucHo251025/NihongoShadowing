import logging
import os
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel
from sqlalchemy import update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..services.youtube_check_marks import TextMark, compare_reading
from ..database import get_db
from ..models.youtube_check_history import YoutubeCheckAttempt
from ..services.ai_limits import ai_turn
from ..services.pronunciation import save_youtube_reading
from ..services.youtube_check_speech import MAX_AUDIO_BYTES, read_recording, recognize_japanese
from ..services.youtube_identity import require_youtube_account, youtube_bearer
from ..services.youtube_subtitles import MAX_PRACTICE_MS


logger = logging.getLogger(__name__)
router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])


class YoutubeCheckScore(BaseModel):
    status: Literal["scored", "not_scored"]
    score: int | None = None
    recognized_text: str | None = None
    message: str | None = None
    # The two sentences in pieces, with the places where they differ.
    reference_marks: list[TextMark] | None = None
    recognized_marks: list[TextMark] | None = None


def _not_scored(message: str) -> YoutubeCheckScore:
    return YoutubeCheckScore(status="not_scored", message=message)


@router.post("/check/score")
def score_check(
    audio: Annotated[UploadFile, File()],
    reference_text: Annotated[str, Form(min_length=1, max_length=8000)],
    video_id: Annotated[str, Form(pattern=r"^[A-Za-z0-9_-]{11}$")],
    start_ms: Annotated[int, Form(ge=0)],
    end_ms: Annotated[int, Form(gt=0)],
    db: Annotated[Session, Depends(get_db)],
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)],
    transcript_id: Annotated[str | None, Form(max_length=128)] = None,
    transcript_revision: Annotated[int | None, Form(ge=1)] = None,
    attempt_id: Annotated[UUID | None, Form()] = None,
    title: Annotated[str | None, Form(max_length=200)] = None,
) -> YoutubeCheckScore:
    if not 0 < end_ms - start_ms <= MAX_PRACTICE_MS:
        return _not_scored("Đoạn kiểm tra không hợp lệ.")
    if (transcript_id is None) != (transcript_revision is None):
        return _not_scored("Thông tin phiên bản phụ đề không đầy đủ.")
    # Recognition is billed per use, so only signed-in learners may ask for it.
    account = require_youtube_account(credentials)
    with ai_turn(db, account, "youtube_check"):
        if attempt_id is not None:
            saved_id = str(attempt_id)
            attempt = YoutubeCheckAttempt(
                account=account, attempt_id=saved_id, video_id=video_id,
                title=(title or "").strip() or "Video YouTube",
                start_ms=start_ms, end_ms=end_ms,
                transcript_id=transcript_id, transcript_revision=transcript_revision,
            )
            db.add(attempt)
            try:
                # Save the pending attempt before contacting the speech provider.
                db.commit()
            except IntegrityError:
                db.rollback()
                if db.get(YoutubeCheckAttempt, (account, saved_id)) is None:
                    raise
                raise HTTPException(409, "Lần kiểm tra này đã được gửi.") from None

        result = _assess(audio, reference_text)
        if attempt_id is not None and result.score is not None:
            db.execute(
                update(YoutubeCheckAttempt)
                .where(
                    YoutubeCheckAttempt.account == account,
                    YoutubeCheckAttempt.attempt_id == saved_id,
                )
                .values(score=result.score)
            )
            db.commit()
            try:
                save_youtube_reading(db, account, saved_id, result.score, result.reference_marks)
            except Exception as error:  # the learner still gets the score
                db.rollback()
                logger.warning("YouTube reading not saved: %s", type(error).__name__)
        return result


def _assess(audio: UploadFile, reference_text: str) -> YoutubeCheckScore:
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
        comparison = compare_reading(reference_text, recognized)
        if comparison is None:
            return _not_scored("Không đủ lời thoại để đối chiếu.")
    except Exception:
        return _not_scored("Dịch vụ nhận dạng gặp lỗi. Hãy thử chấm lại.")
    return YoutubeCheckScore(
        status="scored", score=comparison.score, recognized_text=recognized,
        reference_marks=comparison.reference, recognized_marks=comparison.recognized,
    )
