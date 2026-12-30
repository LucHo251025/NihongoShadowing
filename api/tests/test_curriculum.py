"""Integration tests use an isolated SQLite DB and the real HTTP router."""
import os
os.environ["DATABASE_BACKEND"] = "sqlite"

from copy import deepcopy
from datetime import timedelta
import json
from pathlib import Path
import tempfile
import unittest
import subprocess
import sys

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from api.database import Base, get_db
from sqlalchemy.orm.exc import StaleDataError
from api.models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumAttempt, CurriculumReview, CurriculumProgress
from api.routers.curriculum import router
from api.scripts.seed_curriculum import seed, SEED
from api.services.curriculum_service import now, normalize
from api.services.curriculum_service import exercises as active_exercises
from api.tests.learner_header import use_header_learner


class CurriculumTests(unittest.TestCase):
    def test_n5_star_challenge_excludes_multiple_choice_and_resumes_old_round(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.services.curriculum_service import test_context
        with self.sessions() as db:
            import_dataset(db)
            unit_id = 'n5-25-u003'
            all_questions = active_exercises(db, unit_id, 'integration')
            stars = [q for q in all_questions if q.content['type'] == 'star_order']
            multiple = [q for q in all_questions if q.content['type'] == 'multiple_choice_cloze']
            self.assertTrue(stars)
            self.assertTrue(multiple)
            for state in ({}, {'integration': {'round': 1, 'question_ids': [multiple[0].id]}}):
                bank, selected, *_ = test_context(db, 'learner-a', unit_id, 'integration', state)
                self.assertEqual({q.id for q in bank}, {q.id for q in stars})
                self.assertEqual({q.id for q in selected}, {q.id for q in stars})

    def test_kaiwa_unit2_marks_dialogue_and_spaced_review(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.scripts.install_n5_unit2_practice import install, POSSESSION, PRONOUN
        from api.services.curriculum_service import STAGES

        self.prefix = '/curriculum/units/n5-25-u002'
        with self.sessions() as db:
            import_dataset(db)
            self.assertEqual(install(db), install(db))
            for uid in ['learner-a', 'learner-b']:
                db.add(CurriculumProgress(uid=uid, unit_id='n5-u001',
                    state={stage: {'completed': True} for stage in STAGES}))
            db.add(CurriculumProgress(uid='learner-a', unit_id='n5-25-u002',
                state={'kana_ready': True, **{stage: {'completed': True} for stage in STAGES[:-1]}}))
            db.commit()
        lesson = self.get('')
        word = lesson['unit']['speaking_practice']['cards'][0]['item_id']
        self.assertEqual(self.post('/flashcard-mark', {'item_id': word, 'needs_review': True})['flashcard_marks'], [word])
        self.assertEqual(self.get('/progress')['state']['flashcard_marks'], [word])
        self.assertNotIn('flashcard_marks', self.get('/progress', headers={'X-Firebase-UID': 'learner-b'})['state'])
        self.assertEqual(self.post('/flashcard-mark', {'item_id': word, 'needs_review': False})['flashcard_marks'], [])
        self.post('/flashcard-mark', {'item_id': POSSESSION, 'needs_review': True}, status=422)
        quiz = self.get('/stages/integration/questions')['questions']
        passage = next(q for q in quiz if q['type'] == 'passage_cloze')
        self.assertNotIn('accepted_answers', passage)
        body = {'request_id': 'dialogue-invalid', 'exercise_id': passage['exercise_id'], 'answer': '["b"]'}
        self.post('/answers', body, status=422)
        feedback = self.post('/answers', {**body, 'request_id': 'dialogue-wrong', 'answer': '["b","a"]'})
        self.assertFalse(feedback['correct'])
        self.assertEqual(feedback['incorrect_blank_indexes'], [1])
        reviews = self.get('/reviews')
        matched = next(r for r in reviews if r['item_id'] == POSSESSION)
        self.assertNotIn(PRONOUN, [r['item_id'] for r in reviews])
        self.assertNotEqual(matched['question']['sentence_ja'], passage['sentence_ja'])
        with self.sessions() as db:
            entry = db.query(CurriculumReview).filter_by(uid='learner-a', item_id=POSSESSION).one()
            entry.due_at = now() - timedelta(days=1)
            db.commit()
        review = self.post('/reviews/answers', {
            'request_id': 'dialogue-review', 'exercise_id': matched['question']['exercise_id'], 'answer': 'b'})
        self.assertTrue(review['correct'])

    def test_short_quiz_passes_at_twelve_and_preserves_an_existing_long_round(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.services.curriculum_service import STAGES, test_context
        unit_id = 'n5-25-u002'
        with self.sessions() as db:
            import_dataset(db)
            db.add(CurriculumProgress(uid='learner-a', unit_id='n5-u001',
                state={stage: {'completed': True} for stage in STAGES}))
            db.commit()
            full = active_exercises(db, unit_id, 'vocab_test')
            self.assertGreater(len(full), 15)
            old = {'vocab_test': {'round': 1, 'question_ids': [q.id for q in full]}}
            resumed = test_context(db, 'existing', unit_id, 'vocab_test', old)[1]
            self.assertEqual([q.id for q in resumed], [q.id for q in full])
        self.prefix = '/curriculum/units/' + unit_id
        self.start()
        path = '/stages/vocab_test/questions'
        offered = self.get(path)['questions']
        self.assertEqual(len(offered), 15)
        private = {q['exercise_id']: q for q in self.private_questions('vocab_test')}
        for index, q in enumerate(offered):
            response = self.post('/answers', self.answer_body(private[q['exercise_id']], wrong=index < 3))
            if index == 4:
                resumed = self.get(path)['questions']
                self.assertEqual([q['exercise_id'] for q in resumed], [q['exercise_id'] for q in offered])
                self.assertEqual(sum(q['answered'] for q in resumed), 5)
        self.assertEqual(response['stage_result']['mastery_accuracy'], .8)
        self.assertEqual(response['next_action']['action'], 'grammar_lesson')
        self.assertEqual(len(response['round_results']), 15)

    def test_unit2_repair_replaces_future_questions_and_keeps_graded_history(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.scripts.repair_n5_unit2 import repair,RELEASE
        from api.services.curriculum_service import STAGES
        with self.sessions() as db:
            import_dataset(db)
            db.add(CurriculumProgress(uid='learner-a',unit_id='n5-u001',state={s:{'completed':True} for s in STAGES}))
            db.commit()
        self.prefix='/curriculum/units/n5-25-u002'
        self.start()
        old=self.private_questions('vocab_test')
        self.assertGreater(len(old), 15)
        offered=self.get('/stages/vocab_test/questions')['questions']
        self.assertEqual(len(offered), 15)
        selected={q['exercise_id'] for q in offered}
        excluded=next(q for q in old if q['exercise_id'] not in selected)
        self.post('/answers', self.answer_body(excluded), status=409)
        old=[q for q in old if q['exercise_id'] in selected]
        first_body=self.answer_body(old[0])
        self.post('/answers',first_body)
        self.post('/answers',self.answer_body(old[1],wrong=True))
        with self.sessions() as db:
            attempts=[(a.id,a.exercise_id,a.result) for a in db.query(CurriculumAttempt).all()]
            result=repair(db)
            self.assertEqual(result['release_id'],RELEASE)
            self.assertTrue(repair(db)['already_applied'])
            self.assertEqual([(a.id,a.exercise_id,a.result) for a in db.query(CurriculumAttempt).all()],attempts)
            active=active_exercises(db,'n5-25-u002','vocab_test')
            aliases=db.get(CurriculumUnit,'n5-25-u002').content['exercise_replacements']
            self.assertTrue(all(e.content['type']=='multiple_choice_cloze' for e in active))
            for stage in ['vocab_test','grammar_test','integration']:
                for e in active_exercises(db,'n5-25-u002',stage):
                    text=e.content.get('sentence_ja','')+e.content.get('prefix','')+e.content.get('suffix','')
                    self.assertFalse(any(s in text for s in ['ください','下さい','なければ','ている','持って','しまった','なさい']))
        progress=self.get('/progress')
        self.assertEqual(progress['state']['vocab_test']['answered'],2)
        response=self.get('/stages/vocab_test/questions')
        self.assertEqual(len(response['questions']),len(old))
        self.assertEqual(sum(q['answered'] for q in response['questions']),2)
        first_new=next(e.content for e in active if e.id==aliases[old[0]['exercise_id']])
        self.post('/answers',self.answer_body(first_new),status=409)
        # Replaying the old request remains safe after the content revision.
        self.post('/answers',first_body)
        pending={q['exercise_id'] for q in response['questions'] if not q['answered']}
        remaining=[q for q in self.private_questions('vocab_test') if q['exercise_id'] in pending]
        for i,q in enumerate(remaining):
            final=self.post('/answers',self.answer_body(q,wrong=i<5))
        self.assertTrue(final['round_complete'])
        self.assertEqual(len(final['round_results']),len(old))
        self.assertEqual(final['stage_result']['answered'],len(old))
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumAttempt).count(),len(old))
            self.assertEqual(db.get(CurriculumExercise,old[0]['exercise_id']).content,old[0])
        self.assertEqual(self.get('/progress')['next_action']['action'],'remediate')
        self.post('/stages/vocab_test/retry',{})
        retry=self.get('/stages/vocab_test/questions')['questions']
        self.assertEqual(len(retry),6)
        self.assertTrue(all(q['exercise_id'].startswith('beginner-u002:') for q in retry))
        self.pass_stage('vocab_test')
        self.assertEqual(self.get('/progress')['next_action']['action'],'grammar_lesson')
        self.post('/stages/grammar_lesson/complete')
        self.pass_stage('grammar_test')
        self.pass_stage('integration')
        self.assertEqual(self.get('/progress')['next_action']['action'],'session_complete')

    def test_n3_question_and_feedback_only_annotate_n3_words(self):
        unit_id, item_id, exercise_id = 'n3-u099', 'vocab:test-information', 'test:n3-information'
        with self.sessions() as db:
            unit = deepcopy(db.get(CurriculumUnit,'n5-u001').content)
            unit.update(unit_id=unit_id,level='N3',sequence=99,prerequisite_unit_ids=[],
                vocab_ids=[item_id],grammar_ids=[],active_exercise_ids=[exercise_id])
            db.add(CurriculumUnit(id=unit_id,content=unit))
            db.flush()
            db.add(CurriculumItem(id=item_id,unit_id=unit_id,content={
                'kind':'vocab','level':'N3','source':{'word':'情報','reading':'じょうほう'}}))
            db.add(CurriculumExercise(id=exercise_id,unit_id=unit_id,stage='vocab_test',content={
                'exercise_id':exercise_id,'unit_id':unit_id,'stage':'vocab_test','type':'multiple_choice_cloze',
                'target_item_ids':[item_id],'prompt':'Chọn từ phù hợp.','sentence_ja':'学生は（　）を読みます。',
                'options':[{'id':k,'text':v} for k,v in zip('abcd',['情報','学生','本','経済'])],
                'accepted_answers':['a'],'explanation_vi':'情報 có nghĩa là thông tin.'}))
            db.add(CurriculumProgress(uid='learner-a',unit_id=unit_id,state={
                'kana_ready':True,'flashcards':{'completed':True}}))
            db.commit()
        self.prefix = '/curriculum/units/' + unit_id
        bundle = self.get('')
        self.assertEqual(bundle['furigana']['course_level'],'N3')
        questions = self.get('/stages/vocab_test/questions')
        texts = questions['furigana']['texts']
        self.assertFalse(any(p.get('reading') for p in texts['学生は（　）を読みます。']))
        self.assertFalse(any(p.get('reading') for p in texts['学生']))
        self.assertFalse(any(p.get('reading') for p in texts['経済']))
        self.assertEqual(texts['情報'][0]['reading'],'じょうほう')
        self.assertNotIn('情報 có nghĩa là thông tin.',texts)
        response = self.post('/answers',{'request_id':'furigana-test','exercise_id':exercise_id,'answer':'a'})
        self.assertTrue(response['round_complete'])
        self.assertIn('情報 có nghĩa là thông tin.',response['furigana']['texts'])

    def test_kana_foundation_opens_first_and_unlocks_n5_after_two_stages(self):
        from api.scripts.add_kana_foundation import install, build
        with self.sessions() as db:
            install(db)
            install(db)
            self.assertEqual(db.query(CurriculumExercise).filter_by(unit_id='intro-kana').count(), 20)
        catalog = self.client.get('/curriculum/units?level=N5', headers=self.headers).json()
        self.assertEqual(catalog[0]['unit_id'], 'intro-kana')
        self.assertTrue(catalog[0]['unlocked'])
        self.assertEqual(catalog[0]['learning_stages'], ['flashcards', 'vocab_test'])
        self.assertFalse(catalog[1]['unlocked'])
        self.get('/progress', status=409)
        self.prefix = '/curriculum/units/intro-kana'
        self.assertEqual(self.get('/progress')['next_action']['action'], 'flashcards')
        bundle = self.get('')
        self.assertEqual(len(bundle['unit']['kana_groups']), 20)
        for script in ['Hiragana', 'Katakana']:
            self.assertEqual(sum(len(g['characters']) for g in bundle['unit']['kana_groups'] if g['script']==script),46)
        self.post('/stages/flashcards/complete', {})
        questions = self.private_questions('vocab_test')
        for i, question in enumerate(questions):
            response = self.post('/answers', self.answer_body(question, wrong=i<5))
            if i < len(questions)-1:
                self.assertEqual(self.get('/reviews'), [])
        self.assertEqual(response['next_action']['action'], 'remediate')
        self.assertEqual(len(self.get('/reviews')),5)
        self.post('/stages/vocab_test/retry', {})
        self.assertEqual(self.get('/reviews'), [])
        self.assertEqual(len(self.get('/stages/vocab_test/questions')['questions']), 5)
        for question in questions[:5]:
            self.post('/answers', self.answer_body(question))
        self.assertEqual(self.get('/progress')['next_action']['action'], 'session_complete')
        reviews = self.get('/reviews')
        self.assertEqual(len(reviews),20)
        self.assertTrue(all(r['item_id'] in r['question']['target_item_ids'] for r in reviews))
        with self.sessions() as db:
            review=db.query(CurriculumReview).filter_by(uid='learner-a',unit_id='intro-kana').first()
            due_item=review.item_id
            review.due_at=now()-timedelta(days=1)
            db.commit()
        self.assertEqual(self.get('/progress')['next_action']['action'],'review_due')
        review=next(r for r in self.get('/reviews') if r['item_id']==due_item)
        question=next(q for q in questions if q['exercise_id']==review['question']['exercise_id'])
        self.post('/reviews/answers',self.answer_body(question))
        self.assertEqual(self.get('/progress')['next_action']['action'],'session_complete')
        self.prefix = '/curriculum/units/n5-u001'
        self.assertEqual(self.get('/progress')['next_action']['action'], 'flashcards')
        catalog = self.client.get('/curriculum/units?level=N5', headers=self.headers).json()
        self.assertIsNone(catalog[0]['current_stage'])
        self.assertTrue(catalog[1]['unlocked'])

    def test_kana_quiz_answers_cannot_be_guessed_from_a_pattern(self):
        from api.scripts.add_kana_foundation import build
        from api.services.curriculum_service import public_exercise
        exercises = build()['exercises']
        positions, wrong = [], []
        for exercise in exercises:
            answer = exercise['accepted_answers'][0]
            shown = public_exercise(CurriculumExercise(content=exercise))['options']
            self.assertCountEqual(shown, exercise['options'])
            self.assertEqual(len({o['text'] for o in shown}), 4)
            positions.append([o['id'] for o in shown].index(answer))
            wrong += [o['text'] for o in shown if o['id'] != answer]
        self.assertEqual(set(positions), {0, 1, 2, 3})
        for period in range(1, 6):
            self.assertNotEqual(positions[period:], positions[:-period])
        self.assertEqual({wrong.count(text) for text in wrong}, {3})

    def test_kana_install_does_not_relock_existing_n5_learner(self):
        self.start()
        before = self.get('/progress')
        from api.scripts.add_kana_foundation import install
        with self.sessions() as db:
            install(db)
        self.assertEqual(self.get('/progress'), before)

    def test_dataset_import_map_and_draft_guard(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.scripts.upgrade_n5_25 import upgrade
        with self.sessions() as db:
            first = import_dataset(db)
            self.assertEqual(first, import_dataset(db))
            self.assertEqual(db.query(CurriculumUnit).count(), 739)
            self.assertEqual(db.query(CurriculumItem).count(), 10720)
            self.assertEqual(db.query(CurriculumProgress).count(), 0)
            pilot = db.get(CurriculumUnit, 'n5-u001').content.copy()
            db.add(CurriculumUnit(id='n5-u068', content={'level': 'N5', 'title_vi': 'Old unit', 'status': 'draft_auto_partition_not_publishable'}))
            db.add(CurriculumProgress(uid='existing-learner', unit_id='n5-u001', state={'kana_ready': True}))
            db.commit()
            upgrade(db)
            upgrade(db)
            self.assertEqual(db.get(CurriculumUnit, 'n5-u001').content, pilot)
            self.assertEqual(db.query(CurriculumProgress).one().state, {'kana_ready': True})
            self.assertTrue(db.get(CurriculumUnit, 'n5-u068').content['status'].startswith('archived_'))
        response = self.client.get('/curriculum/units?level=N5', headers=self.headers)
        self.assertEqual(response.status_code, 200)
        units = response.json()
        self.assertEqual(len(units), 25)
        self.assertEqual(units[0]['unit_id'], 'n5-u001')
        self.assertTrue(units[0]['unlocked'])
        self.assertFalse(units[1]['unlocked'])
        self.assertEqual(units[1]['title_vi'], 'Đồ vật và sự sở hữu')
        self.assertNotIn('accepted_answers', json.dumps(units))
        self.assertEqual(self.client.get('/curriculum/units/n5-u068/progress', headers=self.headers).status_code, 410)
        self.assertEqual(self.client.get('/curriculum/units/n5-25-u002/progress', headers=self.headers).status_code, 409)
        self.assertEqual(self.client.get('/curriculum/units/n4-u001/progress', headers=self.headers).status_code, 409)
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumProgress).count(), 1)

    def test_n5_practice_grading_is_private_and_idempotent(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        with self.sessions() as db:
            import_dataset(db)
        response = self.client.get('/curriculum/practice/n5?unit_id=n5-u001', headers=self.headers)
        self.assertEqual(response.status_code, 200)
        bank = response.json()
        self.assertFalse(bank['complete_mock_exam'])
        self.assertNotIn('accepted_answers', json.dumps(bank))
        self.assertNotIn('source_example', json.dumps(bank))
        self.assertNotIn('translation_vi', json.dumps(bank))
        question = bank['questions'][0]
        with self.sessions() as db:
            private = db.get(CurriculumExercise, question['exercise_id']).content
        body = {'exercise_id': question['exercise_id'], 'answer': private['accepted_answers'][0], 'request_id': 'practice-1'}
        path = '/curriculum/practice/answers'
        first = self.client.post(path, headers=self.headers, json=body)
        self.assertEqual(first.status_code, 200, first.text)
        self.assertTrue(first.json()['correct'])
        self.assertEqual(first.json(), self.client.post(path, headers=self.headers, json=body).json())
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumAttempt).count(), 1)
            self.assertEqual(db.query(CurriculumProgress).count(), 0)

    def test_compact_unit_can_complete_all_test_stages(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.services.curriculum_service import STAGES
        with self.sessions() as db:
            import_dataset(db)
            db.add(CurriculumProgress(uid='learner-a', unit_id='n5-u001', state={s: {'completed': True} for s in STAGES}))
            db.commit()
        self.prefix = '/curriculum/units/n5-25-u002'
        self.start()
        self.pass_stage('vocab_test')
        self.post('/stages/grammar_lesson/complete')
        self.pass_stage('grammar_test')
        self.pass_stage('integration')
        self.post('/stages/shadowing_handoff/complete', status=409)
        self.assertEqual(self.get('/progress')['next_action']['action'], 'session_complete')
        catalog = self.client.get('/curriculum/units?level=N5', headers=self.headers).json()
        completed = next(u for u in catalog if u['unit_id'] == 'n5-25-u002')
        following = next(u for u in catalog if u['unit_id'] == 'n5-25-u003')
        self.assertIsNone(completed['current_stage'])
        self.assertEqual(len(completed['completed_stages']), 5)
        self.assertTrue(following['unlocked'])
        self.assertEqual(self.client.get('/curriculum/units/n5-25-u003/progress', headers=self.headers).status_code, 200)

    def setUp(self):
        self.engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
        @event.listens_for(self.engine, "connect")
        def foreign_keys(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
        Base.metadata.create_all(self.engine)
        self.sessions = sessionmaker(self.engine, autoflush=False)
        with self.sessions() as db:
            seed(db)
        app = FastAPI()
        app.include_router(router)
        def override():
            with self.sessions() as db:
                yield db
        app.dependency_overrides[get_db] = override
        use_header_learner(app)
        self.client = TestClient(app)
        self.headers = {"X-Firebase-UID": "learner-a"}
        self.prefix = "/curriculum/units/n5-u001"
        self.serial = 0

    def tearDown(self):
        self.client.close()
        self.engine.dispose()

    def get(self, path, status=200, headers=None):
        response = self.client.get(self.prefix + path, headers=headers or self.headers)
        self.assertEqual(response.status_code, status, response.text)
        return response.json()

    def post(self, path, body=None, status=200):
        response = self.client.post(self.prefix + path, json=body, headers=self.headers)
        self.assertEqual(response.status_code, status, response.text)
        return response.json()

    def start(self):
        self.post("/prerequisites", {"kana_ready": True})
        self.post("/stages/flashcards/complete")

    def answer_body(self, exercise, wrong=False, hinted=False):
        self.serial += 1
        answer = exercise["accepted_answers"][0]
        if wrong:
            if exercise["type"] == "multiple_choice_cloze":
                answer = next(option["id"] for option in exercise["options"] if option["id"] not in exercise["accepted_answers"])
            elif exercise["type"] == "star_order":
                order = json.loads(answer)
                order[0], order[1] = order[1], order[0]
                answer = json.dumps(order)
            else:
                answer = "間違い"
        return {"request_id": f"request-{self.serial}", "exercise_id": exercise["exercise_id"],
                "answer": answer, "hint_used": hinted, "response_ms": 1000}

    def private_questions(self, stage):
        with self.sessions() as db:
            return [deepcopy(e.content) for e in active_exercises(db, self.prefix.rsplit("/", 1)[-1], stage)]

    def pass_stage(self, stage):
        result = None
        remaining = {question["exercise_id"] for question in self.get(f"/stages/{stage}/questions")["questions"]
                     if not question["answered"]}
        for exercise in self.private_questions(stage):
            if exercise["exercise_id"] in remaining:
                result = self.post("/answers", self.answer_body(exercise))
        return result

    def test_seed_idempotent_and_only_pilot(self):
        with self.sessions() as db:
            seed(db)
            self.assertEqual(db.query(CurriculumUnit).count(), 1)
            self.assertEqual(db.query(CurriculumItem).count(), 9)
            self.assertEqual(db.query(CurriculumExercise).count(), 12)
        unit = self.get("")
        self.assertEqual(len(unit["items"]), 9)
        self.assertNotIn("accepted_answers", json.dumps(unit))
        shadowing = self.get("/shadowing")
        self.assertEqual(len(shadowing["script"]), 3)
        self.assertIsNone(shadowing["audio_path"])
        self.assertEqual(self.client.get("/curriculum/units/n5-u002").status_code, 404)

    def test_full_flow_and_user_isolation(self):
        self.assertEqual(self.get("/progress")["next_action"]["action"], "complete_prerequisites")
        self.post("/stages/grammar_lesson/complete", status=409)
        self.start()
        questions = self.get("/stages/vocab_test/questions")
        self.assertEqual(len(questions["questions"]), 6)
        self.assertNotIn("accepted_answers", json.dumps(questions))
        self.assertNotIn("explanation_vi", json.dumps(questions))
        self.assertTrue(all(len(q["options"]) == 4 and q["type"] == "multiple_choice_cloze" for q in questions["questions"]))
        result = self.pass_stage("vocab_test")
        self.assertEqual(result["next_action"]["action"], "grammar_lesson")
        self.post("/stages/grammar_lesson/complete")
        self.assertEqual(self.pass_stage("grammar_test")["next_action"]["action"], "integration")
        result = self.pass_stage("integration")
        self.post("/stages/shadowing_handoff/complete", status=409)
        self.assertNotIn("shadowing_handoff", self.get("/progress")["state"])
        self.assertEqual(result["next_action"]["shadowing_status"], "deferred")
        self.assertEqual(result["next_action"]["action"], "session_complete")
        self.assertEqual(result["next_action"]["long_term_mastery"], "not_yet_measured")
        self.assertEqual(len(self.get("/reviews")), 9)
        self.assertEqual(self.get("/mistakes"), [])
        other = self.get("/progress", headers={"X-Firebase-UID": "learner-b"})
        self.assertEqual(other["next_action"]["action"], "complete_prerequisites")
        self.assertEqual(self.get("/reviews", headers={"X-Firebase-UID": "learner-b"}), [])

    def test_mistakes_first_answers_retry_and_idempotency(self):
        self.start()
        questions = self.private_questions("vocab_test")
        first_body = self.answer_body(questions[0], wrong=True)
        first = self.post("/answers", first_body)
        self.assertFalse(first['correct'])
        self.assertFalse(first['feedback_deferred'])
        mark = {'exercise_id': questions[0]['exercise_id'], 'marked': True}
        self.assertEqual(self.post('/mistake-mark', mark)['mistake_marks'],
                         [questions[0]['exercise_id']])
        self.assertEqual(self.post('/mistake-mark', mark)['mistake_marks'],
                         [questions[0]['exercise_id']])
        saved = self.get('/mistakes')[0]
        self.assertTrue(saved['marked'])
        self.assertEqual(saved['accepted_answers'], first['accepted_answers'])
        self.assertEqual(saved['answer_display'], first['answer_display'])
        self.assertFalse(self.get('/mistakes',
            headers={'X-Firebase-UID': 'learner-b'}))
        self.post('/mistake-mark',
                  {'exercise_id': questions[1]['exercise_id'], 'marked': True},
                  status=422)
        self.assertEqual(self.post('/mistake-mark',
            {**mark, 'marked': False})['mistake_marks'], [])
        self.assertFalse(self.get('/mistakes')[0]['marked'])
        self.assertEqual(self.post("/answers", first_body), first)
        changed = {**first_body, "answer": questions[0]["accepted_answers"][0]}
        self.post("/answers", changed, status=409)
        self.post("/answers", self.answer_body(questions[0]), status=409)
        for index, exercise in enumerate(questions[1:]):
            result = self.post("/answers", self.answer_body(exercise, wrong=index == 0))
        self.assertEqual(result["next_action"]["action"], "remediate")
        self.assertAlmostEqual(result["stage_result"]["first_attempt_accuracy"], 4 / 6)
        self.post("/stages/grammar_lesson/complete", status=409)
        self.post("/stages/vocab_test/retry")
        retry = self.get("/stages/vocab_test/questions")
        self.assertEqual(len(retry["questions"]), 2)
        self.assertEqual(retry["retained_correct"], 4)
        self.assertEqual({q["exercise_id"] for q in retry["questions"]}, {q["exercise_id"] for q in questions[:2]})
        self.post("/answers", self.answer_body(questions[2]), status=409)
        self.assertEqual(self.pass_stage("vocab_test")["next_action"]["action"], "grammar_lesson")
        state = self.get("/progress")["state"]["vocab_test"]
        self.assertAlmostEqual(state["first_attempt_accuracy"], 4 / 6)
        self.assertEqual(state["mastery_accuracy"], 1)
        mistakes = self.get("/mistakes")
        self.assertEqual(len(mistakes), 2)
        self.assertTrue(all(m["prompt"] and m["explanation_vi"] for m in mistakes))
        with self.sessions() as db:
            attempts = db.query(CurriculumAttempt).all()
            self.assertEqual(len(attempts), 8)
            self.assertEqual(sum(not a.correct for a in attempts), 2)
            self.assertEqual({a.round for a in attempts}, {1, 2})
            seed(db)  # exact reseed remains valid after attempts

    def test_retry_again_only_contains_the_still_incorrect_question(self):
        self.start()
        questions = self.private_questions("vocab_test")
        for index, question in enumerate(questions):
            self.post("/answers", self.answer_body(question, wrong=index < 2))
        self.post("/stages/vocab_test/retry")
        self.post("/answers", self.answer_body(questions[0]))
        result = self.post("/answers", self.answer_body(questions[1], wrong=True))
        self.assertEqual(result["next_action"]["action"], "remediate")
        self.post("/stages/vocab_test/retry")
        pending = self.get("/stages/vocab_test/questions")
        self.assertEqual(pending["round"], 3)
        self.assertEqual([q["exercise_id"] for q in pending["questions"]], [questions[1]["exercise_id"]])
        self.assertEqual(pending["retained_correct"], 5)
        result = self.pass_stage("vocab_test")
        self.assertEqual(result["next_action"]["action"], "grammar_lesson")
        self.assertEqual(result["stage_result"]["answered"], 1)
        self.assertEqual(result["stage_result"]["bank_total"], 6)

    def make_review_due(self, question):
        with self.sessions() as db:
            rows = db.query(CurriculumReview).filter_by(uid='learner-a').filter(
                CurriculumReview.item_id.in_(question['target_item_ids'])).all()
            for row in rows:
                row.due_at = now() - timedelta(seconds=1)
            db.commit()

    def daily(self, limit=20, uid='learner-a'):
        response = self.client.get(f'/curriculum/reviews/due?limit={limit}', headers={'X-Firebase-UID': uid})
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def test_daily_review_lists_each_due_question_once_and_shrinks_as_it_is_answered(self):
        self.assertEqual(self.daily(), {'total': 0, 'next_due_at': None, 'questions': []})
        self.start()
        questions = self.private_questions('vocab_test')
        for index, question in enumerate(questions):
            self.post('/answers', self.answer_body(question, wrong=index < 3))
        waiting = self.daily()
        self.assertEqual(waiting['total'], 0)
        self.assertTrue(waiting['next_due_at'].endswith('Z'))
        for question in questions[:3]:
            self.make_review_due(question)
        due = self.daily()
        ids = [entry['question']['exercise_id'] for entry in due['questions']]
        self.assertEqual(due['total'], len(ids))
        self.assertEqual(len(ids), len(set(ids)))
        self.assertGreater(len(ids), 1)
        self.assertNotIn('accepted_answers', json.dumps(due))
        self.assertEqual({entry['unit_id'] for entry in due['questions']}, {'n5-u001'})
        self.assertTrue(all(entry['unit_title_vi'] and entry['furigana'] for entry in due['questions']))
        self.assertEqual(self.daily(limit=0), {**due, 'questions': []})
        self.assertEqual(len(self.daily(limit=1)['questions']), 1)
        self.assertEqual(self.daily(uid='learner-b')['total'], 0)
        private = {question['exercise_id']: question for question in questions}
        for left, key in reversed(list(enumerate(reversed(ids)))):
            self.post('/reviews/answers', self.answer_body(private[key], wrong=left == 0))
            self.assertLessEqual(self.daily()['total'], left)
        self.assertEqual(self.daily()['total'], 0)

    def test_daily_review_covers_all_lessons_oldest_first_and_skips_closed_ones(self):
        from api.scripts.import_curriculum_dataset import import_dataset
        from api.services.curriculum_service import STAGES
        with self.sessions() as db:
            import_dataset(db)
            done = {stage: {'completed': True} for stage in STAGES}
            units = ['n5-25-u002', 'n5-25-u003', 'n5-25-u005']
            for unit_id in ['n5-u001', 'n5-25-u002']:
                db.add(CurriculumProgress(uid='learner-a', unit_id=unit_id, state=done))
            for days, unit_id in enumerate(units, 1):
                question = active_exercises(db, unit_id, 'vocab_test')[0]
                db.add(CurriculumReview(uid='learner-a', unit_id=unit_id, repetitions=1, weak=False,
                    item_id=question.content['target_item_ids'][0], due_at=now() - timedelta(days=days)))
            db.commit()
        # Lesson 5 is still locked, so its question could not be answered.
        self.assertEqual([entry['unit_id'] for entry in self.daily()['questions']], ['n5-25-u003', 'n5-25-u002'])
        with self.sessions() as db:
            unit = db.get(CurriculumUnit, 'n5-25-u003')
            unit.content = {**unit.content, 'status': 'archived_test'}
            db.commit()
        self.assertEqual([entry['unit_id'] for entry in self.daily()['questions']], ['n5-25-u002'])

    def test_correct_due_review_is_not_repeated_in_failed_test_retry(self):
        self.start()
        questions = self.private_questions('vocab_test')
        for index, question in enumerate(questions):
            self.post('/answers', self.answer_body(question, wrong=index < 3))
        self.make_review_due(questions[0])
        response = self.post('/reviews/answers', self.answer_body(questions[0]))
        self.assertTrue(response['correct'])
        self.post('/stages/vocab_test/retry')
        pending = self.get('/stages/vocab_test/questions')
        self.assertEqual({q['exercise_id'] for q in pending['questions']},
                         {q['exercise_id'] for q in questions[1:3]})
        self.assertEqual(pending['retained_correct'], 4)
        result = self.pass_stage('vocab_test')
        self.assertEqual(result['stage_result']['first_attempt_accuracy'], .5)
        self.assertEqual(result['next_action']['action'], 'grammar_lesson')

    def test_review_repairs_an_already_saved_retry_without_an_empty_test(self):
        self.start()
        questions = self.private_questions('vocab_test')
        for index, question in enumerate(questions):
            self.post('/answers', self.answer_body(question, wrong=index < 2))
        self.post('/stages/vocab_test/retry')
        for question in questions[:2]:
            self.make_review_due(question)
            self.post('/reviews/answers', self.answer_body(question))
        progress = self.get('/progress')
        self.assertEqual(progress['next_action']['action'], 'grammar_lesson')
        self.assertTrue(progress['state']['vocab_test']['completed'])
        self.assertEqual(progress['state']['vocab_test']['retained_correct'], 6)
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumAttempt).filter_by(
                stage='vocab_test', round=2).count(), 0)

    def test_hint_or_wrong_review_does_not_clear_failed_questions(self):
        self.start()
        questions = self.private_questions('vocab_test')
        for index, question in enumerate(questions):
            self.post('/answers', self.answer_body(question, wrong=index < 3))
        for index, question in enumerate(questions[:2]):
            self.make_review_due(question)
            self.post('/reviews/answers', self.answer_body(
                question, wrong=index == 0, hinted=index == 1))
        self.post('/stages/vocab_test/retry')
        pending = self.get('/stages/vocab_test/questions')
        self.assertEqual({q['exercise_id'] for q in pending['questions']},
                         {q['exercise_id'] for q in questions[:3]})

    def test_review_of_replacement_repairs_old_question_before_test_finishes(self):
        self.start()
        questions = self.private_questions('vocab_test')
        for question in questions[:3]:
            self.post('/answers', self.answer_body(question, wrong=True))
        replacement = {**questions[0], 'exercise_id': 'replacement:review-repair'}
        with self.sessions() as db:
            unit = db.get(CurriculumUnit, 'n5-u001')
            unit.content = {**unit.content,
                'active_exercise_ids': [replacement['exercise_id']] + [
                    q['exercise_id'] for q in questions[1:]] + [
                    q.id for q in active_exercises(db, unit.id, 'grammar_test')],
                'exercise_replacements': {questions[0]['exercise_id']: replacement['exercise_id']}}
            db.add(CurriculumExercise(id=replacement['exercise_id'], unit_id=unit.id,
                stage='vocab_test', content=replacement))
            db.commit()
        self.make_review_due(replacement)
        self.post('/reviews/answers', self.answer_body(replacement))
        for question in questions[3:]:
            result = self.post('/answers', self.answer_body(question))
        self.assertEqual(result['stage_result']['first_attempt_accuracy'], .5)
        self.post('/stages/vocab_test/retry')
        pending = self.get('/stages/vocab_test/questions')
        self.assertEqual({q['exercise_id'] for q in pending['questions']},
                         {q['exercise_id'] for q in questions[1:3]})

    def test_older_review_cannot_override_a_later_wrong_test_answer(self):
        self.start()
        questions = self.private_questions('vocab_test')
        for index, question in enumerate(questions):
            self.post('/answers', self.answer_body(question, wrong=index < 3))
        self.make_review_due(questions[0])
        self.post('/reviews/answers', self.answer_body(questions[0]))
        # Simulate an older review followed by a genuinely wrong test attempt.
        with self.sessions() as db:
            attempt = db.query(CurriculumAttempt).filter_by(
                stage='vocab_test', exercise_id=questions[0]['exercise_id']).one()
            attempt.id = 1000
            db.commit()
        self.post('/stages/vocab_test/retry')
        pending = self.get('/stages/vocab_test/questions')
        self.assertEqual({q['exercise_id'] for q in pending['questions']},
                         {q['exercise_id'] for q in questions[:3]})

    def test_earlier_full_retry_round_preserves_already_known_words(self):
        self.start()
        questions = self.private_questions("vocab_test")
        for index, question in enumerate(questions):
            self.post("/answers", self.answer_body(question, wrong=index < 2))
        with self.sessions() as db:
            row = db.query(CurriculumProgress).one()
            row.state = {**row.state, "vocab_test": {"round": 2}}
            db.commit()
        pending = self.get("/stages/vocab_test/questions")
        self.assertEqual(len(pending["questions"]), 2)
        self.assertEqual(pending["retained_correct"], 4)
        self.assertEqual(self.pass_stage("vocab_test")["next_action"]["action"], "grammar_lesson")

    def test_old_retry_already_corrected_resumes_without_an_empty_test(self):
        self.start()
        questions = self.private_questions("vocab_test")
        for index, question in enumerate(questions):
            self.post("/answers", self.answer_body(question, wrong=index < 2))
        self.post("/stages/vocab_test/retry")
        self.pass_stage("vocab_test")
        with self.sessions() as db:
            row = db.query(CurriculumProgress).one()
            row.state = {**row.state, "vocab_test": {
                "round": 2, "completed": False, "answered": 2, "total": 6,
            }}
            db.commit()
        progress = self.get("/progress")
        self.assertEqual(progress["next_action"]["action"], "grammar_lesson")
        self.assertEqual(progress["state"]["vocab_test"]["total"], 2)
        self.assertEqual(progress["state"]["vocab_test"]["retained_correct"], 4)
        self.assertEqual(self.get("/progress")["next_action"]["action"], "grammar_lesson")
        with self.sessions() as db:
            self.assertEqual(db.query(CurriculumAttempt).count(), 8)

    def test_due_review_is_graded_and_persisted(self):
        self.start()
        self.pass_stage("vocab_test")
        with self.sessions() as db:
            row = db.query(CurriculumReview).first()
            item_id = row.item_id
            row.due_at = now() - timedelta(seconds=1)
            db.commit()
        self.assertEqual(self.get("/progress")["next_action"]["action"], "review_due")
        self.post("/stages/grammar_lesson/complete", status=409)
        review = next(r for r in self.get("/reviews") if r["item_id"] == item_id)
        with self.sessions() as db:
            exercise = deepcopy(db.get(CurriculumExercise, review["question"]["exercise_id"]).content)
        body = self.answer_body(exercise)
        self.post("/reviews/answers", body)
        self.post("/reviews/answers", body)  # network retry does not advance interval twice
        with self.sessions() as db:
            row = db.query(CurriculumReview).filter_by(item_id=item_id).one()
            self.assertEqual(row.repetitions, 2)
            self.assertFalse(row.weak)
            self.assertGreater(row.due_at, now() + timedelta(days=2))
        self.assertEqual(self.get("/progress")["next_action"]["action"], "grammar_lesson")

    def test_invalid_payload_foreign_exercises_and_hints(self):
        self.assertEqual(self.client.get(self.prefix + "/progress").status_code, 422)
        self.start()
        self.post("/stages/vocab_test/complete", status=422)
        self.post("/answers", {"request_id": "bad", "exercise_id": "other-unit", "answer": "a"}, status=404)
        exercise = self.private_questions("vocab_test")[0]
        body = self.answer_body(exercise)
        self.post("/answers", {**body, "score": 100}, status=422)
        hinted = {**body, "hint_used": True}
        result = self.post("/answers", hinted)
        self.assertTrue(result['correct'])
        self.assertFalse(result['counts_for_score'])
        self.assertEqual(len(self.get('/mistakes')), 1)
        self.pass_stage('vocab_test')
        self.assertEqual(len(self.get('/mistakes')),1)
        self.assertEqual(normalize(" ガクセイ。 "), "がくせい")
        self.assertNotEqual(normalize("わ"), normalize("は"))

    def test_seed_rejects_grading_changes_after_attempts(self):
        self.start()
        self.post("/answers", self.answer_body(self.private_questions("vocab_test")[0]))
        payload = json.loads(SEED.read_text(encoding="utf-8"))
        first = payload["exercises"][0]
        first["accepted_answers"] = [next(o["id"] for o in first["options"] if o["id"] not in first["accepted_answers"])]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "changed.json"
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.sessions() as db:
                with self.assertRaisesRegex(ValueError, "version content"):
                    seed(db, path)

    def test_star_order_grades_the_whole_sentence_and_returns_star_after_submission(self):
        self.start()
        self.pass_stage("vocab_test")
        self.post("/stages/grammar_lesson/complete")
        self.pass_stage("grammar_test")
        question = self.private_questions("integration")[0]
        public = self.get("/stages/integration/questions")["questions"][0]
        self.assertEqual(public["star_index"], 2)
        self.assertNotIn("accepted_answers", public)
        self.assertNotIn("solution", public)
        body = self.answer_body(question)
        self.post("/answers", {**body, "answer": '["a","a","c","d"]'}, status=422)
        self.post("/answers", {**body, "answer": "abc"}, status=422)
        result = self.post("/answers", body)
        self.assertTrue(result["correct"])
        self.assertEqual(result["solution"], "私は学生です。")
        self.assertEqual(result["star_answer"], "学生")

    def test_upgrade_preserves_history_and_completed_stages(self):
        Base.metadata.drop_all(self.engine)
        Base.metadata.create_all(self.engine)
        with self.sessions() as db:
            seed(db, SEED.with_name("n5_unit1.v1.private.json"))
        self.start()
        old = self.private_questions("vocab_test")[0]
        body = self.answer_body(old)
        original_result = self.post("/answers", body)
        self.headers = {"X-Firebase-UID": "learner-b"}
        self.start()
        self.pass_stage("vocab_test")
        with self.sessions() as db:
            seed(db, upgrade=True)
            seed(db, upgrade=True)  # second application cannot reset rounds again
            self.assertEqual(db.query(CurriculumAttempt).count(), 7)
            self.assertEqual(db.query(CurriculumExercise).count(), 24)
            self.assertIsNotNone(db.get(CurriculumExercise, old["exercise_id"]))
        self.assertEqual(self.get("/progress")["next_action"]["action"], "grammar_lesson")
        self.headers = {"X-Firebase-UID": "learner-a"}
        self.assertEqual(self.get("/progress")["next_action"]["round"], 2)
        self.assertEqual(self.post("/answers", body), original_result)
        self.post("/answers", self.answer_body(old), status=409)
        self.assertEqual(self.pass_stage("vocab_test")["next_action"]["action"], "grammar_lesson")

    def test_concurrent_progress_cannot_overwrite_newer_answers(self):
        self.start()
        with self.sessions() as first, self.sessions() as second:
            stale = second.query(CurriculumProgress).one()
            current = first.query(CurriculumProgress).one()
            current.state = {**current.state, "review_events": 1}
            first.commit()
            stale.state = {**stale.state, "review_events": 2}
            with self.assertRaises(StaleDataError):
                second.commit()
            second.rollback()

    def test_vocabulary_reveals_each_submitted_answer_and_keeps_the_round_summary(self):
        self.start()
        questions=self.private_questions('vocab_test')
        self.get('/stages/vocab_test/results',status=409)
        first_body=self.answer_body(questions[0],wrong=True)
        for i,q in enumerate(questions):
            body=first_body if i==0 else self.answer_body(q)
            response=self.post('/answers',body)
            if i<len(questions)-1:
                self.assertEqual(response['correct'], i != 0)
                self.assertTrue(response['accepted_answers'])
                self.assertTrue(response['explanation_vi'])
                self.assertNotIn('round_results', response)
                self.assertEqual(response,self.post('/answers',body))
                progress=self.get('/progress')
                self.assertNotIn('vocab_test_results',progress)
                for key in ['round_accuracy','mastery_accuracy','incorrect_exercise_ids','incorrect_item_ids']:
                    self.assertNotIn(key,progress['state']['vocab_test'])
                self.assertEqual(len(self.get('/mistakes')),1)
                self.assertEqual(len(self.get('/reviews')),1)
                self.get('/stages/vocab_test/results',status=409)
        self.assertTrue(response['round_complete'])
        self.assertEqual(len(response['round_results']),len(questions))
        self.assertFalse(response['round_results'][0]['correct'])
        self.assertTrue(all('accepted_answers' in row for row in response['round_results']))
        self.assertEqual(len(self.get('/stages/vocab_test/results')['round_results']),len(questions))
        self.assertIn('vocab_test_results',self.get('/progress'))
        self.assertEqual(len(self.get('/mistakes')),1)

    def test_main_starts_without_model_api_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = {**os.environ, "GEMINI_API_KEY": "", "GEMINI_API_KEYS": "",
                   "DATABASE_BACKEND": "sqlite", "SQLITE_DATABASE": str(Path(tmp) / "app.db")}
            result = subprocess.run([sys.executable, "-c",
                "import api.main; assert '/curriculum/units' in api.main.app.openapi()['paths']; print('APP_OK')"],
                env=env, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("APP_OK", result.stdout)


if __name__ == "__main__":
    unittest.main()
