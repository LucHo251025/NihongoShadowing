"""What a learner misreads in Shadowing, and how the scores change by week."""
from datetime import datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..models.pronunciation import PronunciationAttempt
from ..models.shadowing_segment import ShadowingSegment
from .japanese_reading import _reading_parts


VIETNAM = timedelta(hours=7)
WEEKS = 8
MAX_WORDS = 20


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def save_attempt(
    db: Session, owner: str, segment_id: int | None, sentence: str,
    accuracy: int, fluency: int, prosody: int, wrong_words: list[str],
) -> None:
    if segment_id is not None and db.get(ShadowingSegment, segment_id) is None:
        segment_id = None
    db.add(PronunciationAttempt(
        owner=owner, segment_id=segment_id, sentence=sentence, accuracy=accuracy,
        fluency=fluency, prosody=prosody, wrong_words=wrong_words, created_at=_now(),
    ))
    db.commit()


def _monday(moment: datetime):
    """The first day of that week in Vietnam."""
    day = (moment + VIETNAM).date()
    return day - timedelta(days=day.weekday())


def _shows_hard_words(attempt: PronunciationAttempt) -> bool:
    """False when the whole reading failed, so single words say little.

    One wrong word can pull a short sentence below 50, so a low score alone is
    not a failed reading.
    """
    letters = sum(char.isalnum() for char in attempt.sentence)
    wrong = sum(len(word) for word in attempt.wrong_words)
    return attempt.accuracy >= 50 or wrong * 2 < letters


def _reading_in(sentence: str, word: str) -> str:
    """How the word is read in this sentence; empty when that is unclear.

    A part of a word has no safe reading of its own: 見 alone is けん, but み in
    見ました.
    """
    start = sentence.find(word)
    end = start + len(word)
    position, reading = 0, ""
    edges = {0}
    for written, kana in _reading_parts(sentence):
        if start <= position < end:
            reading += kana
        position += len(written)
        edges.add(position)
    return reading if {start, end} <= edges else ""


def _hard_words(attempts: list[PronunciationAttempt]) -> list[dict]:
    """Words still misread the last time their sentence was read."""
    latest = {attempt.sentence: attempt for attempt in attempts}
    words: dict[str, dict] = {}
    for attempt in attempts:
        for word in set(attempt.wrong_words):
            entry = words.setdefault(word, {"times": 0, "attempt": None})
            entry["times"] += 1
            if latest[attempt.sentence] is attempt:
                entry["attempt"] = attempt
    unsolved = [(word, entry) for word, entry in words.items() if entry["attempt"]]
    unsolved.sort(key=lambda item: item[1]["attempt"].created_at, reverse=True)
    unsolved.sort(key=lambda item: item[1]["times"], reverse=True)
    return [
        {"word": word, "times": entry["times"], "attempt": entry["attempt"]}
        for word, entry in unsolved[:MAX_WORDS]
    ]


def pronunciation_profile(db: Session, owner: str) -> dict:
    first = _monday(_now()) - timedelta(weeks=WEEKS - 1)
    attempts = list(db.scalars(
        select(PronunciationAttempt)
        .where(
            PronunciationAttempt.owner == owner,
            PronunciationAttempt.created_at >= datetime.combine(first, datetime.min.time()) - VIETNAM,
        )
        .order_by(PronunciationAttempt.created_at, PronunciationAttempt.id)
    ))
    scores: dict = {first + timedelta(weeks=week): [] for week in range(WEEKS)}
    for attempt in attempts:
        scores.setdefault(_monday(attempt.created_at), []).append(attempt.accuracy)

    words = _hard_words([a for a in attempts if _shows_hard_words(a)])
    segment_ids = {word["attempt"].segment_id for word in words} - {None}
    translations = dict(db.execute(
        select(ShadowingSegment.id, ShadowingSegment.translation_vi)
        .where(ShadowingSegment.id.in_(segment_ids))
    ).all()) if segment_ids else {}
    return {
        "attempts": len(attempts),
        "weeks": [
            {
                "start": start.isoformat(),
                "accuracy": round(sum(week) / len(week)) if week else None,
                "attempts": len(week),
            }
            for start, week in sorted(scores.items())
        ],
        "words": [
            {
                "word": word["word"],
                "reading": _reading_in(word["attempt"].sentence, word["word"]),
                "times": word["times"],
                "sentence": word["attempt"].sentence,
                "translation": translations.get(word["attempt"].segment_id),
                "segment_id": (
                    word["attempt"].segment_id
                    if word["attempt"].segment_id in translations else None
                ),
            }
            for word in words
        ],
    }
