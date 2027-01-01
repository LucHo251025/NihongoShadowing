import os
import unittest
from datetime import datetime
from unittest.mock import AsyncMock, patch
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from api.database import Base
from api.models.ai_usage import AiUsage
from api.models.shadowing_segment import ShadowingSegment
from api.routers import evaluation, pronunciation, youtube_check_score
from api.services import pronunciation as service
from api.services import youtube_readings
from api.services.firebase_auth import (
    require_firebase_owner, require_learner, require_youtube_owner,
)
from api.services.youtube_check_marks import TextMark
from api.tests.memory_db import use_memory_db
from api.tests.test_youtube_check_score import wav

SCHOOL = "学校へ行きます。"
WATER = "水をください。"


class PronunciationProfileTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(evaluation.router)
        app.include_router(pronunciation.router)
        app.include_router(youtube_check_score.router)
        self.person = "alice"
        for identity in (require_learner, require_firebase_owner):
            app.dependency_overrides[identity] = lambda: self.person
        app.dependency_overrides[require_youtube_owner] = lambda: f"youtube-{self.person}"
        self.enterContext(patch.object(
            youtube_check_score, "require_youtube_account",
            side_effect=lambda _: f"youtube-{self.person}",
        ))
        engine = use_memory_db(app, self)
        AiUsage.__table__.drop(engine)
        Base.metadata.create_all(engine)
        with Session(engine) as db:
            db.add(ShadowingSegment(id=7, kanji_content=SCHOOL, translation_vi="Tôi đến trường."))
            db.commit()
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        self.enterContext(patch.object(evaluation, "_ai_generate_tip", AsyncMock(return_value="")))
        self.at(2026, 12, 30, 5)

    def at(self, *moment):
        patcher = patch.object(service, "_now", return_value=datetime(*moment))
        patcher.start()
        self.addCleanup(patcher.stop)

    def read(self, sentence, *wrong, accuracy=80, segment_id=None):
        marks = [TextMark(text=word, correct=False) for word in wrong]
        score = evaluation.SentenceScore(accuracy, 70, 60, sentence, marks)
        with patch.object(evaluation, "_score_sentence", AsyncMock(return_value=score)):
            return self.client.post("/evaluate/shadowing", data={
                "expected_text": sentence,
                **({"segment_id": segment_id} if segment_id is not None else {}),
            })

    def watch(self, subtitle, said, attempt_id=None):
        with patch.dict(os.environ, AZURE_SPEECH_KEY="test"), patch.object(
            youtube_check_score, "recognize_japanese", return_value=said
        ):
            response = self.client.post("/youtube/check/score", data={
                "video_id": "9FTKDAXKpKY", "start_ms": 24000, "end_ms": 36000,
                "reference_text": subtitle, "title": "Bài nghe",
                "attempt_id": attempt_id or str(uuid4()),
            }, files={"audio": ("check.wav", wav(b"\x10\x02"), "audio/wav")})
        return response.raise_for_status().json()

    def profile(self):
        return self.client.get("/pronunciation/profile").raise_for_status().json()

    def words(self):
        return [(word["word"], word["times"]) for word in self.profile()["words"]]

    def test_a_misread_word_comes_with_its_sentence_until_it_is_read_well(self):
        self.read(SCHOOL, "学校", segment_id=7)
        self.read(SCHOOL, "学校", segment_id=7)
        self.read(WATER, "水")
        self.assertEqual(self.profile()["words"], [
            {"word": "学校", "reading": "がっこう", "times": 2, "sentence": SCHOOL,
             "translation": "Tôi đến trường.", "segment_id": 7, "video": None},
            {"word": "水", "reading": "みず", "times": 1, "sentence": WATER,
             "translation": None, "segment_id": None, "video": None},
        ])
        self.read(SCHOOL, segment_id=7)
        self.assertEqual(self.words(), [("水", 1)])

    def test_a_reading_follows_the_sentence_or_is_left_out(self):
        self.read("映画を見ました。", "見")
        self.read("昨日、映画を見ました。", "映画")
        self.assertEqual(
            {word["word"]: word["reading"] for word in self.profile()["words"]},
            {"見": "", "映画": "えいが"},
        )

    def test_a_reading_that_failed_as_a_whole_changes_no_words(self):
        self.read(SCHOOL, "学校")
        self.read(SCHOOL, "学校へ行き", accuracy=10)
        self.assertEqual(self.words(), [("学校", 1)])

    def test_one_wrong_word_counts_even_when_it_pulls_the_score_down(self):
        self.read(SCHOOL, "学校", accuracy=45)
        self.assertEqual(self.words(), [("学校", 1)])

    def test_weeks_start_on_monday_in_vietnam(self):
        self.at(2026, 12, 27, 16, 59)  # Sunday 23:59 in Vietnam
        self.read(WATER, accuracy=60)
        self.at(2026, 12, 27, 17)  # Monday 00:00
        self.read(WATER, accuracy=80)
        self.read(WATER, accuracy=91)
        self.at(2026, 12, 30, 5)
        weeks = self.profile()["weeks"]
        self.assertEqual(len(weeks), 8)
        self.assertEqual(weeks[0], {"start": "2026-11-09", "accuracy": None, "attempts": 0})
        self.assertEqual(weeks[-2:], [
            {"start": "2026-12-21", "accuracy": 60, "attempts": 1},
            {"start": "2026-12-28", "accuracy": 86, "attempts": 2},
        ])
        self.at(2027, 3, 1)
        self.assertEqual(self.profile()["attempts"], 0)

    def test_each_learner_sees_only_their_own_profile(self):
        self.read(SCHOOL, "学校")
        self.person = "bob"
        self.assertEqual((self.profile()["attempts"], self.words()), (0, []))
        self.client.app.dependency_overrides.pop(require_firebase_owner)
        self.assertEqual(self.client.get("/pronunciation/profile").status_code, 401)

    def test_an_unknown_segment_or_a_failed_save_still_returns_the_score(self):
        self.assertEqual(self.read(SCHOOL, "学校", segment_id=999).status_code, 200)
        self.assertIsNone(self.profile()["words"][0]["segment_id"])
        with patch.object(evaluation, "save_attempt", side_effect=SQLAlchemyError("offline")):
            self.assertEqual(self.read(SCHOOL).json()["accuracy"], 80)

    def test_words_misread_in_a_video_open_the_same_part_again(self):
        attempt_id = str(uuid4())
        text = "昨日、友達と学校へ行きました。\n水をください。"
        self.watch(text, "昨日、友達と会社へ行きました。水をください。", attempt_id)
        self.assertEqual(self.profile()["words"], [{
            "word": "学校", "reading": "がっこう", "times": 1,
            "sentence": "昨日、友達と学校へ行きました。", "translation": None, "segment_id": None,
            "video": {
                "attempt_id": attempt_id, "video_id": "9FTKDAXKpKY", "title": "Bài nghe",
                "start_ms": 24000, "end_ms": 36000,
                "transcript_id": None, "transcript_revision": None,
            },
        }])
        self.at(2026, 12, 30, 6)
        # Another part of the video with the same sentence also counts as reading it again.
        self.watch("昨日、友達と学校へ行きました。", "昨日、友達と学校へ行きました。")
        self.assertEqual(self.words(), [])

    def test_video_and_shadowing_weeks_stay_apart_but_words_add_up(self):
        self.read(SCHOOL, "学校", accuracy=60)
        self.watch("昨日、友達と学校へ行きました。", "昨日、友達と会社へ行きました。")
        profile = self.profile()
        self.assertEqual(self.words(), [("学校", 2)])
        self.assertEqual((profile["attempts"], profile["youtube"]["attempts"]), (1, 1))
        self.assertEqual(profile["weeks"][-1]["accuracy"], 60)
        self.assertGreater(profile["youtube"]["weeks"][-1]["accuracy"], 60)
        self.person = "bob"
        self.assertEqual((self.profile()["youtube"]["attempts"], self.words()), (0, []))

    def test_a_missed_ending_shows_the_whole_word_and_particles_are_left_out(self):
        marks = [TextMark(text=text, correct=correct) for text, correct in (
            ("友達", True), ("と", False), ("学校へ行き", True), ("まし", False), ("た。", True),
        )]
        self.assertEqual(youtube_readings.sentence_readings(marks), [{
            "sentence": "友達と学校へ行きました。",
            "wrong": [{"word": "行きました", "reading": "いきました"}],
        }])

    def test_a_sentence_that_was_mostly_wrong_lists_no_words(self):
        marks = [TextMark(text="水をください。", correct=False), TextMark(text="学校です。", correct=True)]
        self.assertEqual(
            youtube_readings.sentence_readings(marks), [{"sentence": "学校です。", "wrong": []}])

    def test_a_failed_save_still_returns_the_video_score(self):
        with patch.object(
            youtube_check_score, "save_youtube_reading", side_effect=SQLAlchemyError("offline")
        ):
            self.assertEqual(self.watch(WATER, WATER)["score"], 100)
        self.assertEqual(self.profile()["youtube"]["attempts"], 0)
