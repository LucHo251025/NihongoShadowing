from pathlib import PurePath
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.security import HTTPAuthorizationCredentials
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.youtube_check_history import YoutubeTranscriptSnapshot
from ..services.youtube_identity import require_youtube_account, youtube_bearer
from ..services.youtube_subtitles import MAX_PRACTICE_MS, MAX_SUBTITLE_BYTES, build_transcript


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])


@router.post("/transcript")
def import_transcript(
    file: Annotated[UploadFile, File()],
    video_id: Annotated[str, Form(pattern=r"^[A-Za-z0-9_-]{11}$")],
    start_ms: Annotated[int, Form(ge=0)],
    end_ms: Annotated[int, Form(gt=0)],
    db: Annotated[Session, Depends(get_db)],
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)],
):
    if not 0 < end_ms - start_ms <= MAX_PRACTICE_MS:
        raise HTTPException(422, "Đoạn luyện phải dài hơn 0 giây và tối đa 10 phút.")
    extension = PurePath(file.filename or "").suffix.lower().removeprefix(".")
    if extension not in {"srt", "vtt"}:
        raise HTTPException(415, "Hãy chọn file .srt hoặc .vtt.")
    contents = file.file.read(MAX_SUBTITLE_BYTES + 1)
    if len(contents) > MAX_SUBTITLE_BYTES:
        raise HTTPException(413, "File phụ đề vượt quá 512 KiB.")
    account = require_youtube_account(credentials) if credentials else None
    try:
        transcript = build_transcript(contents, extension, video_id, start_ms, end_ms)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    if account is not None:
        metadata = transcript["transcript"]
        keys = (account, video_id, metadata["id"], metadata["revision"], start_ms, end_ms)
        existing = db.get(YoutubeTranscriptSnapshot, keys)
        if existing is not None:
            return existing.payload
        db.add(YoutubeTranscriptSnapshot(
            account=account, video_id=video_id, transcript_id=metadata["id"],
            transcript_revision=metadata["revision"], start_ms=start_ms, end_ms=end_ms,
            payload=transcript,
        ))
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            existing = db.get(YoutubeTranscriptSnapshot, keys)
            if existing is None:
                raise
            return existing.payload
    return transcript
