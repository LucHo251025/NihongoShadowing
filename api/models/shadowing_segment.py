from sqlalchemy import Boolean, Column, DateTime, Integer, Text, Float, ForeignKey, String
from sqlalchemy.orm import relationship
from ..database import Base

class ShadowingSegment(Base):
    __tablename__ = "shadowing_segments"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    topic_id = Column(Integer, ForeignKey("shadowing_topics.id", ondelete="CASCADE"), nullable=True)
    segment_topic_id = Column(Integer, ForeignKey("segment_topics.id", ondelete="SET NULL"), nullable=True)
    title = Column(String(255), nullable=True)
    order_index = Column(Integer)
    start_time = Column(Float)
    end_time = Column(Float)
    kanji_content = Column(Text, nullable=True)
    furigana = Column(Text, nullable=True)
    romaji = Column(Text, nullable=True)
    sino_vietnamese = Column(Text, nullable=True)
    translation_vi = Column(Text, nullable=True)
    image_url = Column(Text, nullable=True)

    topic = relationship("ShadowingTopic", back_populates="segments")
    segment_topic = relationship("SegmentTopic", back_populates="segments")


class ShadowingSegmentProgress(Base):
    __tablename__ = "shadowing_segment_progress"

    uid = Column(String(128), primary_key=True)
    segment_id = Column(Integer, ForeignKey("shadowing_segments.id", ondelete="CASCADE"), primary_key=True)
    accuracy = Column(Integer, nullable=False)
    fluency = Column(Integer, nullable=False)
    prosody = Column(Integer, nullable=False)
    passed = Column(Boolean, nullable=False)
    practiced_at = Column(DateTime, nullable=False)
