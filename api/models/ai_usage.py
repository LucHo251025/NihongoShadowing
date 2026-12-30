from sqlalchemy import Column, Date, Integer, String

from ..database import Base


class AiUsage(Base):
    """How many times one learner used one AI feature on one day."""
    __tablename__ = "ai_usage"

    account = Column(String(64), primary_key=True)
    day = Column(Date, primary_key=True)
    kind = Column(String(20), primary_key=True)
    used = Column(Integer, nullable=False)
