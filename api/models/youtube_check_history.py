from sqlalchemy import Column, DateTime, Index, Integer, JSON, String, func

from ..database import Base


class YoutubeCheckAttempt(Base):
    __tablename__ = "youtube_check_attempts"

    account = Column(String(64), primary_key=True)
    attempt_id = Column(String(36), primary_key=True)
    video_id = Column(String(11), nullable=False)
    title = Column(String(200), nullable=False)
    start_ms = Column(Integer, nullable=False)
    end_ms = Column(Integer, nullable=False)
    transcript_id = Column(String(128))
    transcript_revision = Column(Integer)
    score = Column(Integer)
    created_at = Column(DateTime, nullable=False, server_default=func.now())

    __table_args__ = (Index("ix_youtube_checks_account_created", "account", "created_at"),)


class YoutubeCheckReading(Base):
    """The sentences of a scored check and the words misread in them."""
    __tablename__ = "youtube_check_readings"

    account = Column(String(64), primary_key=True)
    attempt_id = Column(String(36), primary_key=True)
    accuracy = Column(Integer, nullable=False)
    sentences = Column(JSON, nullable=False)
    created_at = Column(DateTime, nullable=False)  # UTC

    __table_args__ = (Index("ix_youtube_readings_account_created", "account", "created_at"),)


class YoutubeTranscriptSnapshot(Base):
    __tablename__ = "youtube_transcript_snapshots"

    account = Column(String(64), primary_key=True)
    video_id = Column(String(11), primary_key=True)
    transcript_id = Column(String(128), primary_key=True)
    transcript_revision = Column(Integer, primary_key=True)
    start_ms = Column(Integer, primary_key=True)
    end_ms = Column(Integer, primary_key=True)
    payload = Column(JSON, nullable=False)
