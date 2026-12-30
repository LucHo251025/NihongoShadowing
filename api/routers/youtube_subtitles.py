from pathlib import PurePath
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, Response, UploadFile
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import Field, ValidationError
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.youtube_check_history import YoutubeTranscriptSnapshot
from ..services.ai_limits import ai_turn
from ..services.youtube_gemini import YoutubeGenerationError, generate_youtube_cues
from ..services.youtube_identity import require_youtube_account, youtube_bearer
from ..services.youtube_subtitles import (
    MAX_PRACTICE_MS, MAX_SUBTITLE_BYTES, ClipRange, EditedTranscript,
    build_bilingual_transcript, build_transcript, generated_transcript_id,
)


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])
VIDEO_ID = r"^[A-Za-z0-9_-]{11}$"
Database = Annotated[Session, Depends(get_db)]
Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)]


class VideoClip(ClipRange):
    video_id: str = Field(pattern=VIDEO_ID)


def _validate_clip(start_ms: int, end_ms: int):
    if not 0 < end_ms - start_ms <= MAX_PRACTICE_MS:
        raise HTTPException(422, "Đoạn luyện phải dài hơn 0 giây và tối đa 10 phút.")


def _latest(db: Session, account: str, clip: VideoClip):
    return db.scalar(
        select(YoutubeTranscriptSnapshot).where(
            YoutubeTranscriptSnapshot.account == account,
            YoutubeTranscriptSnapshot.video_id == clip.video_id,
            YoutubeTranscriptSnapshot.transcript_id == generated_transcript_id(
                clip.video_id, clip.start_ms, clip.end_ms
            ),
            YoutubeTranscriptSnapshot.start_ms == clip.start_ms,
            YoutubeTranscriptSnapshot.end_ms == clip.end_ms,
        ).order_by(YoutubeTranscriptSnapshot.transcript_revision.desc()).limit(1)
    )


def _save_snapshot(
    db: Session, account: str, transcript: dict, *, replacing: bool = False,
) -> dict:
    metadata = transcript["transcript"]
    video_id = transcript["video_id"]
    start_ms, end_ms = (transcript["range"][key] for key in ("start_ms", "end_ms"))
    keys = (account, video_id, metadata["id"], metadata["revision"], start_ms, end_ms)
    existing = db.get(YoutubeTranscriptSnapshot, keys)
    if existing is None:
        db.add(YoutubeTranscriptSnapshot(
            account=account, video_id=video_id, transcript_id=metadata["id"],
            transcript_revision=metadata["revision"], start_ms=start_ms, end_ms=end_ms,
            payload=transcript,
        ))
        try:
            db.commit()
            return transcript
        except IntegrityError:
            db.rollback()
            existing = db.get(YoutubeTranscriptSnapshot, keys)
            if existing is None:
                raise
    if replacing:
        raise HTTPException(409, "Đã có phiên bản mới hơn. Hãy tải lại bản mới rồi sửa.")
    return existing.payload


def _read_subtitle(file: UploadFile) -> bytes:
    contents = file.file.read(MAX_SUBTITLE_BYTES + 1)
    if len(contents) > MAX_SUBTITLE_BYTES:
        raise HTTPException(413, "File phụ đề vượt quá 512 KiB.")
    return contents


@router.post("/transcript")
def import_transcript(
    file: Annotated[UploadFile, File()],
    video_id: Annotated[str, Form(pattern=VIDEO_ID)],
    start_ms: Annotated[int, Form(ge=0)],
    end_ms: Annotated[int, Form(gt=0)],
    db: Database,
    credentials: Credentials,
):
    _validate_clip(start_ms, end_ms)
    extension = PurePath(file.filename or "").suffix.lower().removeprefix(".")
    if extension not in {"srt", "vtt"}:
        raise HTTPException(415, "Hãy chọn file .srt hoặc .vtt.")
    contents = _read_subtitle(file)
    account = require_youtube_account(credentials) if credentials else None
    try:
        transcript = build_transcript(contents, extension, video_id, start_ms, end_ms)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    return _save_snapshot(db, account, transcript) if account is not None else transcript


@router.get("/transcript/current")
def read_current_transcript(
    video_id: Annotated[str, Query(pattern=VIDEO_ID)],
    start_ms: Annotated[int, Query(ge=0, le=2_147_483_647)],
    end_ms: Annotated[int, Query(gt=0, le=2_147_483_647)],
    db: Database,
    credentials: Credentials,
):
    account = require_youtube_account(credentials)
    _validate_clip(start_ms, end_ms)
    clip = VideoClip(video_id=video_id, start_ms=start_ms, end_ms=end_ms)
    latest = _latest(db, account, clip)
    return latest.payload if latest is not None else Response(status_code=204)


@router.post("/transcript/generate")
def generate_transcript(clip: VideoClip, db: Database, credentials: Credentials):
    account = require_youtube_account(credentials)
    _validate_clip(clip.start_ms, clip.end_ms)
    latest = _latest(db, account, clip)
    if latest is not None:
        return latest.payload
    db.rollback()  # Do not keep a database transaction open during the Gemini request.
    try:
        with ai_turn(db, account, "subtitles"):
            cues = generate_youtube_cues(clip.video_id, clip.start_ms, clip.end_ms)
        transcript = build_bilingual_transcript(cues, clip.video_id, clip.start_ms, clip.end_ms, 1)
    except YoutubeGenerationError as exc:
        raise HTTPException(exc.status, str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    return _save_snapshot(db, account, transcript)


@router.post("/transcript/revisions")
def revise_transcript(
    file: Annotated[UploadFile, File()],
    video_id: Annotated[str, Form(pattern=VIDEO_ID)],
    start_ms: Annotated[int, Form(ge=0, le=2_147_483_647)],
    end_ms: Annotated[int, Form(gt=0, le=2_147_483_647)],
    db: Database,
    credentials: Credentials,
):
    account = require_youtube_account(credentials)
    _validate_clip(start_ms, end_ms)
    try:
        edit = EditedTranscript.model_validate_json(_read_subtitle(file).removeprefix(b"\xef\xbb\xbf"))
    except ValidationError as exc:
        raise HTTPException(422, "File JSON không hợp lệ. Hãy giữ cấu trúc của file đã tải xuống.") from exc
    if (edit.video_id, edit.range.start_ms, edit.range.end_ms) != (video_id, start_ms, end_ms):
        raise HTTPException(422, "File phụ đề thuộc một video hoặc đoạn luyện khác.")
    if edit.transcript.id != generated_transcript_id(video_id, start_ms, end_ms):
        raise HTTPException(422, "Mã phiên bản trong file không khớp với đoạn luyện.")
    clip = VideoClip(video_id=video_id, start_ms=start_ms, end_ms=end_ms)
    latest = _latest(db, account, clip)
    if latest is None:
        raise HTTPException(404, "Không tìm thấy phụ đề gốc trong tài khoản này.")
    if edit.transcript.revision != latest.transcript_revision:
        raise HTTPException(409, "Đã có phiên bản mới hơn. Hãy tải lại bản mới rồi sửa.")
    try:
        transcript = build_bilingual_transcript(
            edit, video_id, start_ms, end_ms, edit.transcript.revision + 1, edited=True,
        )
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    return _save_snapshot(db, account, transcript, replacing=True)
