import os
os.environ['DATABASE_BACKEND']='sqlite'
import unittest
import json
from unittest.mock import patch
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool
from api.database import Base,get_db
from api.models.curriculum import CurriculumUnit,CurriculumExercise,CurriculumProgress
from api.routers.curriculum import router
from api.scripts.install_n4_25_starter import install,build


class N425StarterTests(unittest.TestCase):
    def setUp(self):
        seed={'grammar_id':'grammar:test','sentence':'本を読み（　）。','options':['ます','です','だ','ないです'],
              'answer':0,'vi':'Tôi đọc sách.','explanation':'Dùng mẫu lịch sự.',
              'question':'何を読みますか。','question_vi':'Bạn đọc gì?',
              'reply':'本を読みます。','reply_vi':'Tôi đọc sách.'}
        extra={'sentence':'本を読み（　）。','options':['ます','です','だ','ないです'],'vi':'Tôi đọc sách.'}
        chat={'question':'何を読みますか。','question_vi':'Bạn đọc gì?','reply':'本を読みます。','reply_vi':'Tôi đọc sách.'}
        note={'goal':'Đọc sách.','formation':'Vます','tip':'Dạng lịch sự.'}
        sources={'n4_25_grammar_kaiwa_seeds.json':[seed]*25,'n4_25_grammar_extra.json':[extra]*25,
                 'n4_25_kaiwa_extra.json':[chat]*25,'n4_25_editorial_notes.json':[note]*25,
                 'n4_25_context_vocab.json':[[['本','ほん','sách'],['水','みず','nước']]]*25}
        # Give each word four distinct distractor meanings across the pool.
        sources['n4_25_context_vocab.json'][1]=[['猫','ねこ','mèo'],['犬','いぬ','chó']]
        sources['n4_25_context_vocab.json'][2]=[['山','やま','núi'],['川','かわ','sông']]
        mock=patch('api.scripts.install_n4_25_starter.read_n4_text',side_effect=lambda p:json.dumps(sources[p.name],ensure_ascii=False))
        mock.start();self.addCleanup(mock.stop)

    def test_all_units_open_in_order_and_grade(self):
        engine=create_engine('sqlite://',connect_args={'check_same_thread':False},poolclass=StaticPool)
        Base.metadata.create_all(engine)
        with Session(engine) as db:
            for n in range(1,7):
                db.add(CurriculumUnit(id=f'n4-kaiwa-u{n:03}',content={'level':'N4','status':'published_editorial','lesson_kind':'thematic','prerequisite_unit_ids':[]}))
            db.add(CurriculumProgress(uid='n4-starter-test',unit_id='n4-kaiwa-u006',state={s:{'completed':True} for s in ('flashcards','vocab_test','grammar_lesson','grammar_test','integration')}))
            db.commit()
            self.assertEqual(install(db,dry_run=True)['would_insert'],171)
            self.assertEqual(install(db)['would_insert'],171)
            self.assertEqual(install(db)['would_insert'],0)
        app=FastAPI();app.include_router(router)
        def session():
            with Session(engine) as db: yield db
        app.dependency_overrides[get_db]=session
        with TestClient(app) as client:
            headers={'X-Firebase-UID':'n4-starter-test'}
            def call(method,path,body=None):
                r=client.request(method,'/curriculum'+path,headers=headers,json=body)
                self.assertEqual(r.status_code,200,r.text)
                return r.json()
            for uid,unit in build()[0]:
                prefix='/units/'+uid
                data=call('GET',prefix)
                self.assertEqual(len(data['items']),3)
                self.assertNotIn('accepted_answers',str(data))
                call('POST',prefix+'/prerequisites',{'kana_ready':True})
                for stage in ('flashcards','vocab_test','grammar_lesson','grammar_test','integration'):
                    if stage in ('flashcards','grammar_lesson'):
                        call('POST',prefix+'/stages/'+stage+'/complete');continue
                    questions=call('GET',prefix+'/stages/'+stage+'/questions')['questions']
                    self.assertEqual(len(questions),{'vocab_test':2,'grammar_test':2,'integration':1}[stage])
                    for question in questions:
                        with Session(engine) as db: answer=db.get(CurriculumExercise,question['exercise_id']).content['accepted_answers'][0]
                        result=call('POST',prefix+'/answers',{'exercise_id':question['exercise_id'],'request_id':question['exercise_id'],'answer':answer})
                        self.assertTrue(result['correct'])
                    self.assertTrue(result['stage_result']['completed'])
                self.assertEqual(result['next_action']['action'],'session_complete')
        engine.dispose()
