from sqlalchemy import Column, Integer, JSON, String, UniqueConstraint

from ..database import Base


class YoutubeNotebookEntry(Base):
    __tablename__ = "youtube_notebook_entries"
    __table_args__ = (UniqueConstraint("account", "word_key"),)

    id = Column(Integer, primary_key=True, autoincrement=True)
    account = Column(String(64), nullable=False, index=True)
    word_key = Column(String(64), nullable=False)
    payload = Column(JSON, nullable=False)
