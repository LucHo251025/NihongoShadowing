"""Editorial publishing, public API visibility, and in-flight retry regression checks."""
import os
os.environ['DATABASE_BACKEND']='sqlite'
from copy import deepcopy
import itertools
import json
from pathlib import Path
import tempfile
import unittest
import uuid

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from api.database import Base,get_db
from api.models.curriculum import CurriculumExercise,CurriculumGenerationRun,CurriculumUnit,CurriculumAttempt,CurriculumProgress
from api.routers.curriculum import router
from api.scripts.seed_curriculum import seed
from api.scripts.publish_reviewed_questions import publish,DEFAULT,digest
from api.services.curriculum_service import exercises,grade,now,public_exercise,test_context,test_result
from api.tests.learner_header import use_header_learner


class ReviewedPublicationTests(unittest.TestCase):
    def setUp(self):
        self.engine=create_engine('sqlite://',connect_args={'check_same_thread':False},poolclass=StaticPool)
        Base.metadata.create_all(self.engine)
        self.temp=tempfile.TemporaryDirectory()
        self.path=Path(self.temp.name)/'release.json'
        with Session(self.engine) as db:
            seed(db)
            unit=db.get(CurriculumUnit,'n5-u001')
            vocab=unit.content['vocab_ids'][0]
            grammar=unit.content['grammar_ids'][0]
            self.original_ids=[e.id for e in exercises(db,unit.id,'vocab_test')]
            self.release={'schema_version':1,'source_generation_run_id':'test-run',
                          'review_source':'assistant_editorial_review','official_exam':False,
                          'unit_ids':[unit.id],'entries':[]}
            questions=[('contextual_vocabulary',vocab,{'type':'multiple_choice_cloze','prompt_vi':'Vocabulary fixture',
                'sentence_ja':'これは（　）です。','options':[{'id':k,'text':v} for k,v in zip('abcd',['本','車','犬','猫'])],
                'answer_id':'a','explanation_vi':'Test explanation'}),
                ('sentential_grammar',grammar,{'type':'multiple_choice_cloze','prompt_vi':'Grammar fixture',
                'sentence_ja':'これは本（　）。','options':[{'id':k,'text':v} for k,v in zip('abcd',['です','を','に','で'])],
                'answer_id':'a','explanation_vi':'Test explanation'}),
                ('sentence_composition',grammar,{'type':'star_order','prompt_vi':'Star fixture','prefix':'','suffix':'。',
                'options':[{'id':k,'text':v} for k,v in zip('abcd',['私','は','学生','です'])],
                'correct_order':list('abcd'),'star_index':1,'explanation_vi':'Test explanation'})]
            for kind,target,q in questions:
                self.release['entries'].append({'unit_id':unit.id,'jlpt_item_type':kind,'target_item_ids':[target],
                    'provenance':'editor_authored_supplement','question':q})
            db.add(CurriculumGenerationRun(id='test-run',content={'test_fixture_only':True}))
            db.commit()
        self.save()

    def save(self):
        self.path.write_text(json.dumps(self.release,ensure_ascii=False),encoding='utf-8')

    def tearDown(self):
        self.engine.dispose()
        self.temp.cleanup()

    def test_publication_is_idempotent_and_visible_without_answers(self):
        with Session(self.engine) as db:
            plan=publish(db,self.path,dry_run=True)
            self.assertEqual(plan['inserted'],3)
            self.assertEqual(len(exercises(db,'n5-u001','vocab_test')),6)
            receipt=publish(db,self.path)
            self.assertEqual(receipt['inserted'],3)
            self.assertEqual(publish(db,self.path)['inserted'],0)
            self.assertEqual(db.query(CurriculumProgress).count(),0)
            row=exercises(db,'n5-u001','vocab_test')[0]
            self.assertEqual(row.content['editorial_release_id'],receipt['release_id'])
            self.assertNotIn('accepted_answers',public_exercise(row))
        app=FastAPI();app.include_router(router)
        def override():
            with Session(self.engine) as db:
                yield db
        app.dependency_overrides[get_db]=override
        use_header_learner(app)
        with Session(self.engine) as db:
            db.add(CurriculumProgress(uid='test-user',unit_id='n5-u001',state={'kana_ready':True,'flashcards':{'completed':True}}));db.commit()
        response=TestClient(app).get('/curriculum/units/n5-u001/stages/vocab_test/questions',headers={'x-firebase-uid':'test-user'})
        self.assertEqual(response.status_code,200,response.text)
        q=response.json()['questions'][0]
        self.assertTrue(q['exercise_id'].startswith('reviewed:'))
        self.assertEqual(q['type'],'multiple_choice_cloze')
        self.assertEqual(len(q['options']),4)
        self.assertNotIn('accepted_answers',q)
        self.assertNotIn('explanation_vi',q)
        client=TestClient(app)
        headers={'x-firebase-uid':'test-user'}
        for stage in ['vocab_test','grammar_test','integration']:
            if stage=='grammar_test':
                acknowledged=client.post('/curriculum/units/n5-u001/stages/grammar_lesson/complete',headers=headers)
                self.assertEqual(acknowledged.status_code,200,acknowledged.text)
            response=client.get('/curriculum/units/n5-u001/stages/'+stage+'/questions',headers=headers)
            self.assertEqual(response.status_code,200,response.text)
            for public in response.json()['questions']:
                with Session(self.engine) as db:
                    answer=db.get(CurriculumExercise,public['exercise_id']).content['accepted_answers'][0]
                result=client.post('/curriculum/units/n5-u001/answers',headers=headers,
                    json={'exercise_id':public['exercise_id'],'request_id':str(uuid.uuid4()),'answer':answer})
                self.assertEqual(result.status_code,200,result.text)
                self.assertTrue(result.json()['correct'])
            self.assertTrue(result.json()['stage_result']['completed'])
        self.assertIn(result.json()['next_action']['action'],{'shadowing_handoff','session_complete'})

    def test_new_questions_do_not_expand_an_existing_retry_bank(self):
        with Session(self.engine) as db:
            for i,key in enumerate(self.original_ids):
                db.add(CurriculumAttempt(uid='old-user',unit_id='n5-u001',exercise_id=key,
                    request_id='fixture-'+str(i),stage='vocab_test',round=1,answer='fixture',
                    correct=i!=5,hint_used=False,created_at=now(),result={}))
            db.commit()
            state={'vocab_test':{'round':2,'question_ids':[self.original_ids[-1]]}}
            publish(db,self.path)
            bank,selected,_,_,_=test_context(db,'old-user','n5-u001','vocab_test',state)
            self.assertEqual({e.id for e in bank},set(self.original_ids))
            self.assertEqual([e.id for e in selected],[self.original_ids[-1]])
            self.assertEqual(len(test_context(db,'new-user','n5-u001','vocab_test',{})[0]),7)
            a=db.query(CurriculumAttempt).filter_by(uid='old-user',exercise_id=self.original_ids[-1]).one()
            db.add(CurriculumAttempt(uid='old-user',unit_id='n5-u001',exercise_id=a.exercise_id,
                request_id='fixture-retry',stage='vocab_test',round=2,answer='fixture',correct=True,
                hint_used=False,created_at=now(),result={}));db.flush()
            result=test_result(db,'old-user',db.get(CurriculumUnit,'n5-u001'),'vocab_test',state)
            self.assertTrue(result['completed'])
            self.assertEqual(result['bank_total'],6)
            self.assertEqual(result['retained_correct'],5)

    def test_bad_release_is_rejected_before_any_write(self):
        self.release['entries'][-1]['question']['correct_order']=['a']*4
        self.save()
        with Session(self.engine) as db:
            with self.assertRaises(ValueError):publish(db,self.path)
            self.assertEqual(len(exercises(db,'n5-u001','vocab_test')),6)
            self.assertEqual(db.query(CurriculumExercise).filter(CurriculumExercise.id.like('reviewed:%')).count(),0)

    def test_checked_in_bank_has_25_complete_units_and_grades_all_choices(self):
        data=json.loads(DEFAULT.read_text(encoding='utf-8'))
        self.assertEqual(len(data['unit_ids']),25)
        self.assertEqual(len(data['entries']),75)
        self.assertEqual(sum(e['provenance']=='editor_corrected_model_output' for e in data['entries']),58)
        for entry in data['entries']:
            q=entry['question']
            c=deepcopy(q)
            if q['type']=='star_order':
                c['accepted_answers']=[json.dumps(q['correct_order'])]
                variants=[json.dumps(list(order)) for order in itertools.permutations('abcd')]
            else:
                c['accepted_answers']=[q['answer_id']]
                variants=list('abcd')
                self.assertEqual(q['sentence_ja'].count('（　）'),1)
            row=CurriculumExercise(content=c)
            self.assertEqual(sum(grade(row,v)[0] for v in variants),1)


if __name__=='__main__':unittest.main()
