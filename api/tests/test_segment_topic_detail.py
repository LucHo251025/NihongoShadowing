import unittest

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

import api.main  # noqa: F401  (loads every model)
from api.database import Base, get_db
from api.models.segment_topic import SegmentTopic
from api.models.shadowing_segment import ShadowingSegment
from api.routers import segment_topic


class SegmentTopicDetailTests(unittest.TestCase):
    def test_a_sentence_comes_with_its_romaji(self):
        engine = create_engine(
            "sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool
        )
        self.addCleanup(engine.dispose)
        Base.metadata.create_all(engine)
        session = sessionmaker(bind=engine)
        with session() as db:
            db.add(SegmentTopic(id=1, title="Ở quán", level="N5"))
            db.flush()
            db.add(ShadowingSegment(
                segment_topic_id=1, order_index=1, kanji_content="水をください。",
                romaji="Mizu o kudasai.", sino_vietnamese="Thủy",
            ))
            db.commit()

        def database():
            with session() as db:
                yield db

        app = FastAPI()
        app.include_router(segment_topic.router)
        app.dependency_overrides[get_db] = database
        with TestClient(app) as client:
            segment = client.get("/segment-topics/1").json()["segments"][0]
        self.assertEqual(segment["romaji"], "Mizu o kudasai.")
        self.assertEqual(segment["sino_vietnamese"], "Thủy")


if __name__ == "__main__":
    unittest.main()
