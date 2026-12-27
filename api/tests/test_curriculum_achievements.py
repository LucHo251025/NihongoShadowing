import os
os.environ['DATABASE_BACKEND']='sqlite'
import unittest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from api.database import Base,get_db
from api.models.curriculum import CurriculumUnit,CurriculumProgress,CurriculumAchievement,CurriculumExercise
from api.routers.curriculum import router
from api.services.curriculum_achievements import N5_UNITS
from api.services.curriculum_service import STAGES
from api.tests.learner_header import use_header_learner


class AchievementTests(unittest.TestCase):
    def setUp(self):
        self.engine=create_engine('sqlite://',connect_args={'check_same_thread':False},poolclass=StaticPool)
        Base.metadata.create_all(self.engine)
        with Session(self.engine) as db:
            for uid in N5_UNITS:
                db.add(CurriculumUnit(id=uid,content={
                    'unit_id':uid,'level':'N5','status':'published_editorial',
                    'vocab_ids':[],'grammar_ids':[],'prerequisite_unit_ids':[]}))
            db.commit()
        app=FastAPI()
        app.include_router(router)
        def override():
            with Session(self.engine) as db: yield db
        app.dependency_overrides[get_db]=override
        use_header_learner(app)
        self.client=TestClient(app)

    def tearDown(self):
        self.client.close()
        self.engine.dispose()

    def complete(self, learner='alice', missing=None):
        with Session(self.engine) as db:
            for uid in N5_UNITS:
                db.add(CurriculumProgress(uid=learner,unit_id=uid,
                    state={'kana_ready':True,
                           **{s:{'completed':True} for s in STAGES if (uid,s)!=missing}}))
            db.commit()

    def awards(self, learner='alice'):
        response=self.client.get('/curriculum/achievements',headers={'X-Firebase-UID':learner})
        self.assertEqual(response.status_code,200,response.text)
        return response.json()

    def test_incomplete_or_missing_curriculum_never_earns_medal(self):
        self.assertEqual(self.awards(),[])
        self.complete(missing=(N5_UNITS[7],'grammar_test'))
        self.assertEqual(self.awards(),[])
        with Session(self.engine) as db:
            row=db.query(CurriculumProgress).filter_by(uid='alice',unit_id=N5_UNITS[7]).one()
            row.state={**row.state,'grammar_test':{'completed':True}}
            db.get(CurriculumUnit,N5_UNITS[-1]).content={'level':'N5','status':'draft_auto_partition_not_publishable'}
            db.commit()
        self.assertEqual(self.awards(),[])

    def test_existing_completion_is_awarded_once_and_persists_for_account(self):
        self.complete()
        first=self.awards()
        self.assertEqual(len(first),1)
        self.assertEqual(first[0]['required_units'],25)
        self.assertEqual(first[0]['issuer'],'TokyoNihongo')
        self.assertEqual(first,self.awards())
        self.assertEqual(self.awards('bob'),[])
        self.complete('bob')
        self.assertNotEqual(self.awards('bob')[0]['id'],first[0]['id'])
        # Later course revisions do not revoke an already earned award.
        with Session(self.engine) as db:
            db.get(CurriculumUnit,N5_UNITS[-1]).content={'level':'N5','status':'draft_auto_partition_not_publishable'}
            db.commit()
            self.assertEqual(db.query(CurriculumAchievement).count(),2)
        self.assertEqual(first,self.awards())

    def test_final_submission_automatically_creates_medal_without_claim_request(self):
        self.complete(missing=(N5_UNITS[-1],'integration'))
        with Session(self.engine) as db:
            db.add(CurriculumExercise(id='last-question',unit_id=N5_UNITS[-1],stage='integration',content={
                'exercise_id':'last-question','unit_id':N5_UNITS[-1],'target_item_ids':[],
                'type':'multiple_choice_cloze','prompt':'Chọn đáp án.',
                'options':[{'id':'a','text':'はい'},{'id':'b','text':'いいえ'}],
                'accepted_answers':['a'],'explanation_vi':'Đáp án đúng là はい.'}))
            db.commit()
        response=self.client.post('/curriculum/units/'+N5_UNITS[-1]+'/answers',
            headers={'X-Firebase-UID':'alice'},
            json={'exercise_id':'last-question','answer':'a','request_id':'finish-n5'})
        self.assertEqual(response.status_code,200,response.text)
        self.assertEqual(response.json()['next_action']['action'],'session_complete')
        with Session(self.engine) as db:
            self.assertEqual(db.query(CurriculumAchievement).filter_by(uid='alice').count(),1)
        self.assertEqual(len(self.awards()),1)

    def test_old_small_pilot_cannot_be_mistaken_for_full_level(self):
        self.complete()
        with Session(self.engine) as db:
            db.delete(db.get(CurriculumUnit,N5_UNITS[-1]))
            db.commit()
        self.assertEqual(self.awards(),[])
