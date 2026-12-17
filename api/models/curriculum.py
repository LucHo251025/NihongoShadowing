"""Pilot curriculum is separate from the legacy client-written lesson scores."""
from sqlalchemy import Column, String, Integer, Boolean, DateTime, JSON, ForeignKey, UniqueConstraint
from ..database import Base


class CurriculumUnit(Base):
    __tablename__ = "curriculum_units"
    id = Column(String(64), primary_key=True)
    content = Column(JSON, nullable=False)


class CurriculumItem(Base):
    __tablename__ = "curriculum_items"
    id = Column(String(100), primary_key=True)
    unit_id = Column(String(64), ForeignKey("curriculum_units.id"), nullable=False)
    content = Column(JSON, nullable=False)


class CurriculumExercise(Base):
    __tablename__ = "curriculum_exercises"
    id = Column(String(150), primary_key=True)
    unit_id = Column(String(64), ForeignKey("curriculum_units.id"), nullable=False)
    stage = Column(String(32), nullable=False)
    content = Column(JSON, nullable=False)


class CurriculumGenerationRun(Base):
    __tablename__ = 'curriculum_generation_runs'
    id = Column(String(64), primary_key=True)
    content = Column(JSON, nullable=False)


class CurriculumAchievement(Base):
    __tablename__ = 'curriculum_achievements'
    id = Column(String(64), primary_key=True)
    uid = Column(String(128), nullable=False)
    code = Column(String(64), nullable=False)
    earned_at = Column(DateTime, nullable=False)
    content = Column(JSON, nullable=False)
    __table_args__ = (UniqueConstraint('uid', 'code'),)


class CurriculumProgress(Base):
    __tablename__ = "curriculum_progress"
    id = Column(Integer, primary_key=True)
    uid = Column(String(128), nullable=False)
    unit_id = Column(String(64), ForeignKey("curriculum_units.id"), nullable=False)
    state = Column(JSON, nullable=False, default=dict)
    version = Column(Integer, nullable=False, default=1)
    __table_args__ = (UniqueConstraint("uid", "unit_id"),)
    __mapper_args__ = {"version_id_col": version}


class CurriculumAttempt(Base):
    __tablename__ = "curriculum_attempts"
    id = Column(Integer, primary_key=True)
    uid = Column(String(128), nullable=False)
    unit_id = Column(String(64), ForeignKey("curriculum_units.id"), nullable=False)
    exercise_id = Column(String(150), ForeignKey("curriculum_exercises.id"), nullable=False)
    request_id = Column(String(64), nullable=False)
    stage = Column(String(32), nullable=False)
    round = Column(Integer, nullable=False)
    answer = Column(String(2000), nullable=False)
    correct = Column(Boolean, nullable=False)
    hint_used = Column(Boolean, nullable=False)
    response_ms = Column(Integer, nullable=True)
    created_at = Column(DateTime, nullable=False)
    result = Column(JSON, nullable=False)
    __table_args__ = (UniqueConstraint("uid", "request_id"),)


class CurriculumReview(Base):
    __tablename__ = "curriculum_reviews"
    id = Column(Integer, primary_key=True)
    uid = Column(String(128), nullable=False)
    unit_id = Column(String(64), ForeignKey("curriculum_units.id"), nullable=False)
    item_id = Column(String(100), ForeignKey("curriculum_items.id"), nullable=False)
    due_at = Column(DateTime, nullable=False)
    repetitions = Column(Integer, nullable=False, default=0)
    weak = Column(Boolean, nullable=False, default=True)
    __table_args__ = (UniqueConstraint("uid", "item_id"),)


class CurriculumStudyTime(Base):
    __tablename__ = 'curriculum_study_time'
    id = Column(Integer, primary_key=True)
    uid = Column(String(128), nullable=False, index=True)
    event_id = Column(String(64), nullable=False)
    seconds = Column(Integer, nullable=False)
    created_at = Column(DateTime, nullable=False)
    __table_args__ = (UniqueConstraint('uid', 'event_id'),)
