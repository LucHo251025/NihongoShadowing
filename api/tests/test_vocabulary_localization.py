import os
os.environ['DATABASE_BACKEND']='sqlite'
from copy import deepcopy
import json
import unittest
from api.models.curriculum import CurriculumExercise,CurriculumItem
from api.scripts.localize_n5_vocabulary import DEFAULT
from api.services.vocabulary_localization import localized_feedback
from api.services.curriculum_service import public_exercise


class VocabularyLocalizationTests(unittest.TestCase):
    def test_unit3_reason_explains_the_sentence_clue_after_grading(self):
        exercise = CurriculumExercise(stage='vocab_test', content={
            'exercise_id': 'n5-25-u003:vocab:18046e46a1:cloze',
            'type': 'multiple_choice_cloze',
            'sentence_ja': '（　）がほどけてるよ。',
        })
        feedback = localized_feedback(None, exercise, {'accepted_answers': ['ネクタイ']})
        self.assertIn('ほどけている', feedback['vocabulary_reason_vi'])
        self.assertIn('nút thắt', feedback['vocabulary_reason_vi'])
        self.assertEqual(feedback['completed_sentence_ja'], 'ネクタイがほどけてるよ。')
        self.assertNotIn('vocabulary_reason_vi', public_exercise(exercise))
        self.assertNotIn('completed_sentence_ja', public_exercise(exercise))

    def test_all_n5_words_have_vietnamese_pronunciation_and_example(self):
        rows=json.loads(DEFAULT.read_text(encoding='utf-8'))['items']
        self.assertEqual(len(rows),674)
        for key,note in rows.items():
            for field in ['word','reading','romaji','meaning_vi','usage_vi']:
                self.assertTrue(note[field].strip(),(key,field))
            self.assertTrue(note['example']['ja'].strip(),key)
            self.assertTrue(note['example']['vi'].strip(),key)
        zubon=rows['vocab:10fe0704ca']
        self.assertEqual(zubon['meaning_vi'],'quần dài')
        self.assertEqual(zubon['romaji'],'zubon')
        self.assertIn('履く',zubon['usage_vi'])

    def test_old_feedback_is_localized_without_mutating_history_or_leaking_into_question(self):
        note=json.loads(DEFAULT.read_text(encoding='utf-8'))['items']['vocab:10fe0704ca']
        item=CurriculumItem(content={'kind':'vocab','vocabulary_note':note})
        class DB:
            def get(self,model,key):return item
        exercise=CurriculumExercise(content={'type':'multiple_choice_cloze','target_item_ids':['vocab:10fe0704ca'],
            'prompt':'Điền từ.','sentence_ja':'（　）です。','options':[{'id':'a','text':'ズボン'}]})
        stored={'correct':False,'explanation_vi':'Nghĩa nguồn (Anh): trousers.','stage_result':{'answered':1}}
        before=deepcopy(stored)
        result=localized_feedback(DB(),exercise,stored)
        self.assertIn('quần dài',result['explanation_vi'])
        self.assertNotIn('trousers',result['explanation_vi'])
        self.assertEqual(result['vocabulary_notes'][0]['romaji'],'zubon')
        self.assertEqual(stored,before)
        self.assertNotIn('vocabulary_notes',public_exercise(exercise))


if __name__=='__main__':unittest.main()
