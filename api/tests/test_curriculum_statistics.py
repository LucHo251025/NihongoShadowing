import os
os.environ['DATABASE_BACKEND'] = 'sqlite'
import unittest
from datetime import datetime, timedelta
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool
from api.database import Base, get_db
from api.models.curriculum import CurriculumUnit, CurriculumExercise, CurriculumProgress, CurriculumAttempt
from api.routers.curriculum import router
from api.tests.learner_header import use_header_learner

class StatisticsTest(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine('sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool)
        Base.metadata.create_all(self.engine)
        self.sessions = sessionmaker(bind=self.engine)
        app = FastAPI()
        app.include_router(router)
        def database():
            with self.sessions() as db:
                yield db
        app.dependency_overrides[get_db] = database
        use_header_learner(app)
        self.client = TestClient(app)
        self.headers = {'X-Firebase-UID': 'alice'}
        with self.sessions() as db:
            db.add(CurriculumUnit(id='u1', content={'vocab_ids': ['v1', 'v2']}))
            db.add(CurriculumExercise(id='q1', unit_id='u1', stage='vocab_test', content={}))
            db.add(CurriculumProgress(uid='alice', unit_id='u1', state={s: {'completed': True} for s in ('flashcards','vocab_test','grammar_lesson','grammar_test','integration')}))
            for i, correct in enumerate([True, False, True]):
                db.add(CurriculumAttempt(uid='alice', unit_id='u1', exercise_id='q1', request_id=str(i), stage='vocab_test', round=1, answer='x', correct=correct, hint_used=False, created_at=datetime.utcnow(), result={}))
            db.commit()

    def tearDown(self):
        self.client.close()
        self.engine.dispose()

    def test_statistics_use_actual_curriculum_data_and_are_user_scoped(self):
        body = {'event_id':'unique', 'seconds':15}
        self.assertEqual(self.client.post('/curriculum/study-time', headers=self.headers, json=body).status_code, 200)
        self.assertEqual(self.client.post('/curriculum/study-time', headers=self.headers, json=body).status_code, 200)
        result = self.client.get('/curriculum/statistics', headers=self.headers).json()
        self.assertEqual((result['total_xp'], result['correct_answers'], result['answers']), (20, 2, 3))
        self.assertEqual((result['lessons_done'], result['flashcards_done'], result['study_seconds']), (1, 2, 15))
        self.assertEqual(result['xp_last_7_days'][-1], 20)
        other = self.client.get('/curriculum/statistics', headers={'X-Firebase-UID':'bob'}).json()
        self.assertEqual((other['answers'], other['study_seconds'], other['lessons_done']), (0, 0, 0))
        self.assertEqual(self.client.post('/curriculum/study-time', headers=self.headers, json={'event_id':'unique', 'seconds':16}).status_code, 409)
        self.assertEqual(self.client.post('/curriculum/study-time', headers=self.headers, json={'event_id':'new', 'seconds':31}).status_code, 422)

if __name__ == '__main__':
    unittest.main()
