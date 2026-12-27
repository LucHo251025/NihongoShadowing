import unittest
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.routers import dictionary, evaluation, tts
from api.services import firebase_auth


class PaidRouteTests(unittest.TestCase):
    def test_speech_scoring_and_dictionary_need_a_sign_in(self):
        checked = 0
        with patch.object(
            firebase_auth.id_token, 'verify_firebase_token', side_effect=ValueError('forged')
        ):
            for module in (tts, evaluation, dictionary):
                app = FastAPI()
                app.include_router(module.router)
                client = TestClient(app)
                for route in module.router.routes:
                    path = route.path.replace('{character}', 'x')
                    for method in route.methods - {'HEAD'}:
                        for headers in ({}, {'Authorization': 'Bearer forged'}):
                            with self.subTest(method=method, path=path, headers=headers):
                                response = client.request(method, path, headers=headers)
                                self.assertEqual(response.status_code, 401)
                        checked += 1
        self.assertEqual(checked, 9)
