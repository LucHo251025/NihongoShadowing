import os
import unittest
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from api.database import Base, get_db
from api.models.user_profile import UserProfile
from api.routers import curriculum, shadowing_result, user_profile, user_progress
from api.services import firebase_auth

PROJECT = 'nihongo-shadowing-98ab5'


def verify(token, request, **options):
    if not token.startswith('signed-'):
        raise ValueError('bad signature')
    return {
        'aud': PROJECT, 'iss': f'https://securetoken.google.com/{PROJECT}',
        'sub': token.removeprefix('signed-'),
    }


class LearnerIdentityTests(unittest.TestCase):
    def setUp(self):
        engine = create_engine(
            'sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool
        )
        self.addCleanup(engine.dispose)
        Base.metadata.create_all(engine)
        sessions = sessionmaker(engine)

        def database():
            with sessions() as db:
                yield db

        self.routers = (curriculum, user_profile, user_progress)
        app = FastAPI()
        for module in (*self.routers, shadowing_result):
            app.include_router(module.router)
        app.dependency_overrides[get_db] = database
        self.client = TestClient(app)
        with sessions() as db:
            db.add(UserProfile(user_firebase_id='alice', jlpt_level='N4'))
            db.commit()
        self.enterContext(
            patch.object(firebase_auth.id_token, 'verify_firebase_token', side_effect=verify))

    def test_every_personal_route_refuses_a_plain_uid(self):
        # Lesson content is the same for everyone.
        shared = {
            '/curriculum/units/{unit_id}', '/curriculum/units/{unit_id}/shadowing',
        }
        checked = 0
        for module in self.routers:
            for route in module.router.routes:
                if route.path in shared:
                    continue
                path = route.path.replace('{unit_id}', 'u1').replace('{stage}', 'vocab_test')
                path = path.replace('{lesson_id}', '1')
                self.assertNotIn('{', path)
                for method in route.methods - {'HEAD'}:
                    for headers in (
                        {'X-Firebase-UID': 'alice'},
                        {'X-Firebase-UID': 'alice', 'Authorization': 'Bearer forged'},
                    ):
                        with self.subTest(method=method, path=path):
                            response = self.client.request(method, path, headers=headers)
                            self.assertEqual(response.status_code, 401)
                    checked += 1
        self.assertEqual(checked, 25)

    def test_the_signed_token_decides_the_learner(self):
        def level(uid):
            # The old header must not win over the sign-in.
            return self.client.get('/profile/', headers={
                'Authorization': f'Bearer signed-{uid}', 'X-Firebase-UID': 'alice'}).json()

        self.assertEqual(level('alice')['jlpt_level'], 'N4')
        self.assertIsNone(level('mallory')['jlpt_level'])
        self.client.put('/profile/level', json={'jlpt_level': 'N1'},
                        headers={'Authorization': 'Bearer signed-mallory'})
        self.assertEqual(level('mallory')['jlpt_level'], 'N1')
        self.assertEqual(level('alice')['jlpt_level'], 'N4')

    def test_old_results_are_for_admins(self):
        with patch.dict(os.environ, {'ADMIN_EMAILS': 'boss@example.com'}):
            for headers, status in (({}, 401), ({'Authorization': 'Bearer signed-alice'}, 403)):
                self.assertEqual(self.client.get(
                    '/shadowing/results/user/1', headers=headers).status_code, status)
                self.assertEqual(self.client.post(
                    '/shadowing/results/', headers=headers, json={}).status_code, status)
