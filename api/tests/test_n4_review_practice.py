"""Check that the edited N4 preview can be completed without touching user data."""
import os
os.environ['DATABASE_BACKEND'] = 'sqlite'
import unittest
from copy import deepcopy
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from api.database import Base, get_db
from api.models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise
from api.routers.curriculum import router
from api.scripts.install_n4_review_practice import install, REVISIONS, RUN, UNIT


class N4ReviewPracticeTests(unittest.TestCase):
    def test_preview_stages_and_grading(self):
        engine = create_engine('sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool)
        Base.metadata.create_all(engine)
        with Session(engine) as db:
            db.add(CurriculumUnit(id='source',content={'level':'N4','status':'draft_auto_partition_not_publishable'}))
            db.flush()
            for i, (key, *_rest) in enumerate(REVISIONS):
                kind = key.split(':')[0]
                content = {'level':'N4','kind':kind,'source':{'word':'仮','reading':'かり','romaji':'kari','pattern':'〜仮'}}
                db.add(CurriculumItem(id=key,unit_id='source',content=content))
                db.add(CurriculumExercise(id=f'draft-{i}',unit_id='source',stage='generated_draft',content={
                    'generation_run_id':RUN,'target_item_ids':[key],'jlpt_item_type':'kanji_reading' if kind=='vocab' else 'grammar_recognition'}))
            db.commit()
            self.assertEqual(install(db)['reviewed_questions'],8)
            self.assertFalse(install(db)['created'])
        app = FastAPI()
        app.include_router(router)
        def session():
            with Session(engine) as db:
                yield db
        app.dependency_overrides[get_db] = session
        with TestClient(app) as client:
            headers={'X-Firebase-UID':'preview-test'}
            def call(method,path,body=None):
                response=client.request(method,'/curriculum/units/'+UNIT+path,headers=headers,json=body)
                self.assertEqual(response.status_code,200,response.text)
                return response.json()
            self.assertEqual(len(call('GET','')['items']),8)
            call('POST','/prerequisites',{'kana_ready':True})
            for stage in ['flashcards','vocab_test','grammar_lesson','grammar_test','integration']:
                if stage in ('flashcards','grammar_lesson'):
                    call('POST','/stages/'+stage+'/complete')
                    continue
                questions=call('GET','/stages/'+stage+'/questions')['questions']
                self.assertEqual(len(questions),{'vocab_test':4,'grammar_test':4,'integration':1}[stage])
                for question in questions:
                    with Session(engine) as db:
                        answer=db.get(CurriculumExercise,question['exercise_id']).content['accepted_answers'][0]
                    result=call('POST','/answers',{'exercise_id':question['exercise_id'],'request_id':question['exercise_id'],'answer':answer})
                    self.assertTrue(result['correct'])
                self.assertTrue(result['stage_result']['completed'])
            self.assertEqual(result['next_action']['action'],'session_complete')
        engine.dispose()
