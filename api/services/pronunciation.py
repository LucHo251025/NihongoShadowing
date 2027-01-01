"""What a learner misreads, and how the scores change by week."""
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..models.pronunciation import PronunciationAttempt
from ..models.shadowing_segment import ShadowingSegment
from ..models.youtube_check_history import YoutubeCheckAttempt, YoutubeCheckReading
from .japanese_reading import _reading_parts
from .youtube_check_marks import TextMark
from .youtube_readings import sentence_readings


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


def save_youtube_reading(
    db: Session, account: str, attempt_id: str, accuracy: int, marks: list[TextMark]
) -> None:
    db.add(YoutubeCheckReading(
        account=account, attempt_id=attempt_id, accuracy=accuracy,
        sentences=sentence_readings(marks), created_at=_now(),
    ))
    db.commit()


@dataclass(frozen=True)
class _SentenceReading:
    """One sentence as it was read once, in Shadowing or in a video."""
    sentence: str
    created_at: datetime
    wrong: dict[str, str | None]  # the word and its reading, when already known
    segment_id: int | None = None
    video: YoutubeCheckAttempt | None = None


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


def _hard_words(readings: list[_SentenceReading]) -> list[tuple[str, int, _SentenceReading]]:
    """Words still misread the last time their sentence was read, with how often."""
    latest = {reading.sentence: reading for reading in readings}
    times: dict[str, int] = {}
    unsolved: dict[str, _SentenceReading] = {}
    for reading in readings:
        for word in reading.wrong:
            times[word] = times.get(word, 0) + 1
            if latest[reading.sentence] is reading:
                unsolved[word] = reading
    words = sorted(unsolved.items(), key=lambda item: item[1].created_at, reverse=True)
    words.sort(key=lambda item: times[item[0]], reverse=True)
    return [(word, times[word], reading) for word, reading in words[:MAX_WORDS]]


def _weeks(first, scores: list[tuple[datetime, int]]) -> list[dict]:
    weeks: dict = {first + timedelta(weeks=week): [] for week in range(WEEKS)}
    for created_at, accuracy in scores:
        weeks.setdefault(_monday(created_at), []).append(accuracy)
    return [
        {
            "start": start.isoformat(),
            "accuracy": round(sum(week) / len(week)) if week else None,
            "attempts": len(week),
        }
        for start, week in sorted(weeks.items())
    ]


def _video(attempt: YoutubeCheckAttempt | None) -> dict | None:
    """What the app needs to open the same part of the video again."""
    return attempt and {
        key: getattr(attempt, key) for key in (
            "attempt_id", "video_id", "title", "start_ms", "end_ms",
            "transcript_id", "transcript_revision",
        )
    }


def pronunciation_profile(db: Session, owner: str, youtube_owner: str) -> dict:
    first = _monday(_now()) - timedelta(weeks=WEEKS - 1)
    since = datetime.combine(first, datetime.min.time()) - VIETNAM
    attempts = list(db.scalars(
        select(PronunciationAttempt)
        .where(PronunciationAttempt.owner == owner, PronunciationAttempt.created_at >= since)
        .order_by(PronunciationAttempt.created_at, PronunciationAttempt.id)
    ))
    checks = list(db.scalars(
        select(YoutubeCheckReading)
        .where(YoutubeCheckReading.account == youtube_owner, YoutubeCheckReading.created_at >= since)
        .order_by(YoutubeCheckReading.created_at, YoutubeCheckReading.attempt_id)
    ))
    # Not a join: MySQL refuses one when the two tables compare text differently.
    videos = {
        video.attempt_id: video for video in db.scalars(
            select(YoutubeCheckAttempt).where(
                YoutubeCheckAttempt.account == youtube_owner,
                YoutubeCheckAttempt.attempt_id.in_([check.attempt_id for check in checks]),
            )
        )
    } if checks else {}

    readings = [
        _SentenceReading(
            attempt.sentence, attempt.created_at, dict.fromkeys(attempt.wrong_words),
            segment_id=attempt.segment_id,
        )
        for attempt in attempts if _shows_hard_words(attempt)
    ] + [
        _SentenceReading(
            part["sentence"], check.created_at,
            {wrong["word"]: wrong["reading"] for wrong in part["wrong"]},
            video=videos.get(check.attempt_id),
        )
        for check in checks for part in check.sentences
    ]
    readings.sort(key=lambda reading: reading.created_at)
    words = _hard_words(readings)
    segment_ids = {reading.segment_id for _, _, reading in words} - {None}
    translations = dict(db.execute(
        select(ShadowingSegment.id, ShadowingSegment.translation_vi)
        .where(ShadowingSegment.id.in_(segment_ids))
    ).all()) if segment_ids else {}
    # The two kinds of practice are scored differently (pronunciation in
    # Shadowing, recognized words in videos), so their weeks stay apart.
    return {
        "attempts": len(attempts),
        "weeks": _weeks(first, [(attempt.created_at, attempt.accuracy) for attempt in attempts]),
        "youtube": {
            "attempts": len(checks),
            "weeks": _weeks(first, [(check.created_at, check.accuracy) for check in checks]),
        },
        "words": [
            {
                "word": word,
                "reading": (
                    _reading_in(reading.sentence, word)
                    if reading.wrong[word] is None else reading.wrong[word]
                ),
                "times": times,
                "sentence": reading.sentence,
                "translation": translations.get(reading.segment_id),
                "segment_id": reading.segment_id if reading.segment_id in translations else None,
                "video": _video(reading.video),
            }
            for word, times, reading in words
        ],
    }
