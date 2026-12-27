"""Exercise the actual six-lesson N4 release through the HTTP grader."""
import os
os.environ['DATABASE_BACKEND'] = 'sqlite'
from copy import deepcopy
import unittest

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from api.database import Base, get_db
from api.models.curriculum import CurriculumGenerationRun, CurriculumExercise, CurriculumProgress
from api.routers.curriculum import router
from api.scripts.install_n4_kaiwa import build, install
from api.tests.learner_header import use_header_learner


class N4KaiwaTests(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine('sqlite://', connect_args={'check_same_thread':False}, poolclass=StaticPool)
        Base.metadata.create_all(self.engine)
        self.app = FastAPI()
        self.app.include_router(router)
        def db_session():
            with Session(self.engine) as db:
                yield db
        self.app.dependency_overrides[get_db] = db_session
        use_header_learner(self.app)
        self.client = TestClient(self.app)
        self.headers = {'X-Firebase-UID':'course-test'}

    def tearDown(self):
        self.client.close()
        self.engine.dispose()

    def source_run(self):
        # Synthetic fixture is confined to the in-memory test database.
        with Session(self.engine) as db:
            db.add(CurriculumGenerationRun(id='test-only-completed-run', content={
                'levels':['N4','N3','N2'], 'training_report':{'training_completed':True}}))
            db.commit()

    def call(self, method, path, body=None):
        response = self.client.request(method, '/curriculum'+path, headers=self.headers, json=body)
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def test_course_has_grounded_targets_and_contextual_speaking(self):
        units, items, questions = build()
        self.assertEqual(len(units), 6)
        self.assertEqual(len(items), 48)
        self.assertEqual(len(questions), 108)
        for uid, unit in units:
            self.assertEqual(len(unit['vocab_ids']), 6)
            self.assertEqual(len(unit['grammar_ids']), 2)
            self.assertEqual(len(unit['speaking_practice']['cards']), 3)
            for card in unit['speaking_practice']['cards']:
                self.assertIn(card['item_id'],unit['vocab_ids'])
                for key in ['question_ja','question_vi','cue_vi','model_ja','model_vi']:
                    self.assertTrue(card[key])
            for key, owner, content in items:
                if owner == uid:
                    self.assertEqual(content['level'], 'N4')
                    self.assertTrue(content['source_item_id'])

    def test_all_six_lessons_pass_and_only_schedule_their_own_words(self):
        self.source_run()
        with Session(self.engine) as db:
            first = install(db, 'test-only-completed-run')
            self.assertEqual(first['would_insert'], 162)
            self.assertEqual(install(db, 'test-only-completed-run')['would_insert'], 0)
        for uid, unit in build()[0]:
            prefix = '/units/'+uid
            public = self.call('GET', prefix)
            self.assertEqual(len(public['items']),8)
            self.assertNotIn('accepted_answers',str(public))
            self.call('POST',prefix+'/prerequisites',{'kana_ready':True})
            for stage in ['flashcards','vocab_test','grammar_lesson','grammar_test','integration']:
                if stage in {'flashcards','grammar_lesson'}:
                    self.call('POST',prefix+'/stages/'+stage+'/complete')
                    continue
                questions = self.call('GET',prefix+'/stages/'+stage+'/questions')['questions']
                self.assertEqual(len(questions), {'vocab_test':15,'grammar_test':2,'integration':1}[stage])
                for q in questions:
                    with Session(self.engine) as db:
                        answer = db.get(CurriculumExercise,q['exercise_id']).content['accepted_answers'][0]
                    result = self.call('POST',prefix+'/answers',dict(
                        exercise_id=q['exercise_id'], request_id=q['exercise_id'], answer=answer))
                    self.assertTrue(result['correct'])
                self.assertTrue(result['stage_result']['completed'])
            self.assertEqual(result['next_action']['action'],'session_complete')
            reviews = self.call('GET',prefix+'/reviews')
            self.assertEqual({r['item_id'] for r in reviews}, set(unit['vocab_ids']+unit['grammar_ids']))
        with Session(self.engine) as db:
            before = [deepcopy(row.state) for row in db.query(CurriculumProgress)]
            install(db,'test-only-completed-run')
            self.assertEqual(before,[row.state for row in db.query(CurriculumProgress)])

    def test_install_needs_real_run_evidence_and_dry_run_does_not_publish(self):
        with Session(self.engine) as db:
            result=install(db,dry_run=True)
            self.assertEqual(result['would_insert'],162)
            self.assertEqual(db.query(CurriculumExercise).count(),0)
            with self.assertRaises(ValueError):
                install(db,'missing')
