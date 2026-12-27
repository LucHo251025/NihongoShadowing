import unittest

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from api.database import Base, get_db
from api.models.curriculum import CurriculumExercise, CurriculumItem, CurriculumUnit
from api.routers import admin_curriculum
from api.services.firebase_auth import require_admin


class AdminCurriculumTests(unittest.TestCase):
    def setUp(self):
        engine = create_engine(
            'sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool
        )
        self.addCleanup(engine.dispose)
        Base.metadata.create_all(engine, tables=[
            model.__table__ for model in (CurriculumUnit, CurriculumItem, CurriculumExercise)
        ])
        self.session = sessionmaker(engine)
        self.app = FastAPI()
        self.app.include_router(admin_curriculum.router)

        def database():
            with self.session() as db:
                yield db

        self.app.dependency_overrides[get_db] = database
        self.app.dependency_overrides[require_admin] = lambda: 'boss@example.com'
        self.client = TestClient(self.app)
        with self.session() as db:
            db.add_all([
                CurriculumUnit(id='n4-u001', content={
                    'level': 'N4', 'title_vi': 'Nháp',
                    'status': 'draft_auto_partition_not_publishable'}),
                CurriculumUnit(id='n5-25-u010', content={
                    'level': 'N5', 'title_vi': 'Mười', 'sequence': 10, 'status': 'published'}),
                CurriculumUnit(id='n5-25-u002', content={
                    'level': 'N5', 'title_vi': 'Hai', 'sequence': 2, 'status': 'published',
                    'active_exercise_ids': ['q2']}),
                CurriculumItem(id='vocab:1', unit_id='n5-25-u002', content={
                    'kind': 'vocab', 'level': 'N5', 'translation_vi': 'đông',
                    'source': {'word': '東', 'reading': 'ひがし', 'meanings': ['east'],
                               'examples': [{'ja': '東の空'}]}}),
                CurriculumItem(id='kanji:1', unit_id='n4-u001', content={
                    'kind': 'kanji', 'level': 'N4', 'translation_vi': None,
                    'source': {'character': '合', 'onyomi': ['ゴウ'], 'kunyomi': ['あ.う'],
                               'meanings': ['fit', 'suit']}}),
                CurriculumExercise(id='q1', unit_id='n5-25-u002', stage='vocab_test',
                                   content={'prompt': 'Cũ', 'accepted_answers': ['ひがし']}),
                CurriculumExercise(id='q2', unit_id='n5-25-u002', stage='vocab_test', content={
                    'prompt': 'Chọn', 'accepted_answers': ['b'],
                    'options': [{'id': 'a', 'text': '西'}, {'id': 'b', 'text': '東'}]}),
            ])
            db.commit()

    def test_everything_needs_an_admin(self):
        del self.app.dependency_overrides[require_admin]
        for path in ('', '/items', '/units/n5-25-u002'):
            self.assertEqual(self.client.get(f'/admin/curriculum{path}').status_code, 401, path)

    def test_overview_counts_what_learners_get(self):
        data = self.client.get('/admin/curriculum').json()
        self.assertEqual(
            [(u['unit_id'], u['state'], u['vocab'], u['kanji'], u['exercises'])
             for u in data['units']],
            [('n5-25-u002', 'open', 1, 0, 1), ('n5-25-u010', 'open', 0, 0, 0),
             ('n4-u001', 'draft', 0, 1, 0)])
        self.assertEqual([(row['level'], row['units'], row['open']) for row in data['levels']],
                         [('N5', 2, 2), ('N4', 1, 0), ('N3', 0, 0), ('N2', 0, 0), ('N1', 0, 0)])

    def test_unit_shows_words_and_answers(self):
        data = self.client.get('/admin/curriculum/units/n5-25-u002').json()
        self.assertEqual(data['items'][0]['text'], '東')
        self.assertEqual(data['items'][0]['meaning_vi'], 'đông')
        self.assertEqual([(q['exercise_id'], q['in_use'], q['answers']) for q in data['exercises']],
                         [('q2', True, ['東']), ('q1', False, ['ひがし'])])
        self.assertEqual(self.client.get('/admin/curriculum/units/none').status_code, 404)

    def test_search_covers_reading_meaning_and_missing_translations(self):
        def ids(**params):
            return [row['item_id'] for row in self.client.get(
                '/admin/curriculum/items', params=params).json()['items']]

        self.assertEqual(ids(), ['vocab:1', 'kanji:1'])
        self.assertEqual(ids(q='ĐÔNG'), ['vocab:1'])
        self.assertEqual(ids(q='ひが'), ['vocab:1'])
        self.assertEqual(ids(q='suit'), ['kanji:1'])
        self.assertEqual(ids(kind='kanji'), ['kanji:1'])
        self.assertEqual(ids(missing_vi=True), ['kanji:1'])
        self.assertEqual(ids(offset=1), ['kanji:1'])
        with self.session() as db:
            db.add(CurriculumItem(id='grammar:1', unit_id='n5-25-u002', content={
                'kind': 'grammar', 'level': 'N5', 'source': {'pattern': '〜だ', 'meaning': 'is'}}))
            db.commit()
        self.assertEqual(ids(), ['vocab:1', 'grammar:1', 'kanji:1'])
        self.assertEqual(
            self.client.get('/admin/curriculum/items', params={'level': 'N9'}).status_code, 422)
