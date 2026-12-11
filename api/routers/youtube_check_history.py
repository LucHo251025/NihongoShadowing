from typing import Annotated

from fastapi import APIRouter, Depends, Query
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.youtube_check_history import YoutubeCheckAttempt
from ..services.youtube_identity import require_youtube_account, youtube_bearer


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])
PAGE_SIZE = 30


class HistoryEntry(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    video_id: str
    title: str
    start_ms: int
    end_ms: int
    score: int | None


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
