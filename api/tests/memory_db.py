from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from api.database import get_db
from api.models.ai_usage import AiUsage


def use_memory_db(app, test):
    """Counts AI turns in memory, never in the developer's database."""
    engine = create_engine(
        "sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool
    )
    test.addCleanup(engine.dispose)
    AiUsage.__table__.create(engine)

    def open_db():
        with Session(engine) as db:
            yield db

    app.dependency_overrides[get_db] = open_db
    return engine
