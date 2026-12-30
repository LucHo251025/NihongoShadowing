import os
import unittest
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import (
    admin, category, lesson, roleplay, segment_topic, segments, shadowing_topic, tts,
    upload, vocabulary,
)
from api.services import firebase_auth

PROJECT = 'nihongo-shadowing-98ab5'
# Learners use these; everything else that changes data belongs to admins.
LEARNER_WRITES = {
    ('PUT', '/segment-topics/{seg_topic_id}/progress/{seg_id}'),
    ('POST', '/roleplay/session'),
    ('PATCH', '/roleplay/session/{session_id}/mode'),
    ('POST', '/roleplay/chat'),
    ('POST', '/roleplay/session/{session_id}/review'),
    ('POST', '/tts/sample'),
}


def claims(**changes):
    return {
        'aud': PROJECT, 'iss': f'https://securetoken.google.com/{PROJECT}',
        'sub': 'user-1', 'email': 'Boss@example.com', 'email_verified': True, **changes,
    }


class AdminAccessTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        self.admin_routes = [('GET', '/admin/overview')]
        for module in (
            admin, category, lesson, roleplay, segment_topic, segments, shadowing_topic,
            tts, upload, vocabulary,
        ):
            app.include_router(module.router)
            for route in module.router.routes:
                for method in route.methods - {'GET', 'HEAD'}:
                    if (method, route.path) not in LEARNER_WRITES:
                        self.admin_routes.append((method, route.path))
        self.client = TestClient(app)

    def call(self, method, path, **kwargs):
        for name in ('category', 'lesson', 'vocabulary', 'seg_topic', 'seg', 'topic', 'scenario'):
            path = path.replace(f'{{{name}_id}}', '1')
        self.assertNotIn('{', path)
        return self.client.request(method, path, **kwargs)

    def test_every_content_change_needs_an_admin(self):
        self.assertEqual(len(self.admin_routes), 29)
        signed_in = {'headers': {'Authorization': 'Bearer token'}}
        with patch.dict(os.environ, {'ADMIN_EMAILS': 'boss@example.com'}), patch.object(
            firebase_auth.id_token, 'verify_firebase_token',
            return_value=claims(email='learner@example.com'),
        ):
            for method, path in self.admin_routes:
                with self.subTest(method=method, path=path):
                    self.assertEqual(self.call(method, path).status_code, 401)
                    self.assertEqual(self.call(method, path, **signed_in).status_code, 403)

    def test_only_verified_listed_emails_are_admins(self):
        for listed, changes, allowed in (
            ('other@example.com, boss@example.com', {}, True),
            ('', {}, False),
            (' , ', {'email': ''}, False),
            ('boss@example.com', {'email_verified': False}, False),
            ('boss@example.com', {'email': None}, False),
        ):
            with self.subTest(listed=listed, changes=changes), patch.dict(
                os.environ, {'ADMIN_EMAILS': listed}
            ), patch.object(
                firebase_auth.id_token, 'verify_firebase_token', return_value=claims(**changes)
            ):
                # An admin gets past the lock and is told that the file is missing.
                response = self.client.post('/upload/', headers={'Authorization': 'Bearer token'})
                self.assertEqual(response.status_code, 422 if allowed else 403)

    def test_a_token_from_another_project_is_refused(self):
        with patch.dict(os.environ, {'ADMIN_EMAILS': 'boss@example.com'}), patch.object(
            firebase_auth.id_token, 'verify_firebase_token', return_value=claims(aud='other')
        ):
            response = self.client.post('/upload/', headers={'Authorization': 'Bearer token'})
        self.assertEqual(response.status_code, 401)
