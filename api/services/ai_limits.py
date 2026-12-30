"""Daily limits per learner for features that call a paid AI service."""
import os
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from hashlib import sha256

from fastapi import HTTPException
from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..models.ai_usage import AiUsage


VIETNAM = timezone(timedelta(hours=7))

# kind: (environment variable, default turns a day, name shown to the learner)
LIMITS = {
    "chat": ("AI_DAILY_CHAT", 60, "chat với AI"),
    "speech": ("AI_DAILY_SPEECH", 150, "chấm phát âm"),
    "youtube_check": ("AI_DAILY_YOUTUBE_CHECK", 60, "chấm điểm YouTube"),
    "subtitles": ("AI_DAILY_SUBTITLES", 10, "tạo phụ đề YouTube"),
    "voice": ("AI_DAILY_VOICE", 200, "tạo giọng đọc mẫu"),
}


def _today():
    return datetime.now(VIETNAM).date()


def _limit(kind: str) -> int:
    variable, default, _ = LIMITS[kind]
    value = os.getenv(variable, "").strip()
    return int(value) if value.isdecimal() else default


def _take(db: Session, key: dict, kind: str) -> None:
    limit = _limit(kind)
    row = [getattr(AiUsage, name) == value for name, value in key.items()]
    # Counting in the UPDATE itself keeps simultaneous requests under the limit.
    count = update(AiUsage).where(*row, AiUsage.used < limit).values(used=AiUsage.used + 1)
    if limit > 0:
        if db.execute(count).rowcount:
            db.commit()
            return
        # MySQL keeps a lock after finding no row; two of those would block each other.
        db.rollback()
        if db.scalar(select(AiUsage.used).where(*row)) is None:
            db.add(AiUsage(**key, used=1))
            try:
                db.commit()
                return
            except IntegrityError:  # another request just added today's row
                db.rollback()
                if db.execute(count).rowcount:
                    db.commit()
                    return
    db.rollback()
    raise HTTPException(
        429,
        f"Bạn đã dùng hết {limit} lượt {LIMITS[kind][2]} hôm nay. "
        "Hãy quay lại sau 0 giờ (giờ Việt Nam).",
    )


@contextmanager
def ai_turn(db: Session, account: str, kind: str):
    """Use one of today's turns; it is given back when the service fails."""
    key = {
        # Hashed because MySQL would not tell apart uids that differ only in case.
        "account": sha256(account.encode()).hexdigest(),
        "day": _today(),
        "kind": kind,
    }
    _take(db, key, kind)
    try:
        yield
    except Exception as error:
        if not isinstance(error, HTTPException) or error.status_code >= 500:
            db.rollback()
            db.execute(
                update(AiUsage)
                .where(*(getattr(AiUsage, name) == value for name, value in key.items()))
                .values(used=AiUsage.used - 1)
            )
            db.commit()
        raise
