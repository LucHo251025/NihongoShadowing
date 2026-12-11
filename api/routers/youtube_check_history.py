from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.youtube_check_history import YoutubeCheckAttempt, YoutubeTranscriptSnapshot
from ..services.youtube_identity import require_youtube_account, youtube_bearer


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])
PAGE_SIZE = 30


class HistoryEntry(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    attempt_id: str
    video_id: str
    title: str
    start_ms: int
    end_ms: int
    score: int | None
    transcript_id: str | None
    transcript_revision: int | None


class HistoryPage(BaseModel):
    entries: list[HistoryEntry]
    next_offset: int | None


@router.get("/check/history")
def read_history(
    db: Annotated[Session, Depends(get_db)],
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)],
    offset: Annotated[int, Query(ge=0)] = 0,
) -> HistoryPage:
    account = require_youtube_account(credentials)
    rows = list(db.scalars(
        select(YoutubeCheckAttempt)
        .where(YoutubeCheckAttempt.account == account)
        .order_by(YoutubeCheckAttempt.created_at.desc(), YoutubeCheckAttempt.attempt_id.desc())
        .offset(offset)
        .limit(PAGE_SIZE + 1)
    ))
    return HistoryPage(
        entries=[HistoryEntry.model_validate(row) for row in rows[:PAGE_SIZE]],
        next_offset=offset + PAGE_SIZE if len(rows) > PAGE_SIZE else None,
    )


@router.get("/check/history/{attempt_id}/transcript")
def read_history_transcript(
    attempt_id: UUID,
    db: Annotated[Session, Depends(get_db)],
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)],
):
    account = require_youtube_account(credentials)
    attempt = db.get(YoutubeCheckAttempt, (account, str(attempt_id)))
    if attempt is None:
        raise HTTPException(404, "Không tìm thấy lượt kiểm tra.")
    if attempt.transcript_id is not None and attempt.transcript_revision is not None:
        snapshot = db.get(YoutubeTranscriptSnapshot, (
            account, attempt.video_id, attempt.transcript_id, attempt.transcript_revision,
            attempt.start_ms, attempt.end_ms,
        ))
        if snapshot is not None:
            return snapshot.payload
    return Response(status_code=204)
