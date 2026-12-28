"""Opening a lesson for the first time sends several requests at once."""
import os
os.environ["DATABASE_BACKEND"] = "sqlite"

from pathlib import Path
import tempfile
import unittest

from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker

from api.database import Base
from api.models.curriculum import CurriculumProgress, CurriculumUnit
from api.services import curriculum_service as service


class FirstOpenTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        engine = create_engine(f"sqlite:///{(Path(folder.name) / 'test.db').as_posix()}")
        self.addCleanup(engine.dispose)
        Base.metadata.create_all(engine)
        self.sessions = sessionmaker(bind=engine)
        with self.sessions() as db:
            db.add(CurriculumUnit(id='unit', content={'status': 'published'}))
            db.commit()

    def test_a_request_that_loses_the_race_uses_the_saved_progress(self):
        with self.sessions() as db:
            def other_request_wins(*_):
                with self.sessions() as other:
                    other.add(CurriculumProgress(uid='learner', unit_id='unit', state={'kana_ready': True}))
                    other.commit()

            event.listen(db, 'before_flush', other_request_wins, once=True)
            row = service.progress(db, 'learner', 'unit')
            self.assertEqual(row.state, {'kana_ready': True})
            # The request can still save its own change afterwards.
            row.state = {**row.state, 'mistake_marks': ['q1']}
            db.commit()
        with self.sessions() as db:
            saved = db.query(CurriculumProgress).one()
            self.assertEqual(saved.state, {'kana_ready': True, 'mistake_marks': ['q1']})

    def test_the_first_request_creates_empty_progress(self):
        with self.sessions() as db:
            self.assertEqual(service.progress(db, 'learner', 'unit').state, {})
            db.commit()
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumProgress).count(), 1)

    def test_reading_the_state_does_not_create_progress(self):
        with self.sessions() as db:
            self.assertEqual(service.progress_state(db, 'learner', 'unit'), {})
            db.commit()
            self.assertEqual(db.query(CurriculumProgress).count(), 0)


if __name__ == '__main__':
    unittest.main()
