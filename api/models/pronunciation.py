from sqlalchemy import JSON, Column, DateTime, ForeignKey, Index, Integer, String, Text

from ..database import Base


class PronunciationAttempt(Base):
    """One scored Shadowing recording; the recording itself is not kept."""
    __tablename__ = "pronunciation_attempts"

    id = Column(Integer, primary_key=True, autoincrement=True)
    owner = Column(String(64), nullable=False)
    segment_id = Column(
        Integer, ForeignKey("shadowing_segments.id", ondelete="SET NULL"), nullable=True
    )
    sentence = Column(Text, nullable=False)
    accuracy = Column(Integer, nullable=False)
    fluency = Column(Integer, nullable=False)
    prosody = Column(Integer, nullable=False)
    wrong_words = Column(JSON, nullable=False)
    created_at = Column(DateTime, nullable=False)  # UTC

    __table_args__ = (Index("ix_pronunciation_owner_created", "owner", "created_at"),)
