import json
import unittest
from api.scripts.build_n4_25_lesson_drafts import build, OUT


class LessonDraftTests(unittest.TestCase):
    def test_lessons_are_source_grounded_and_remain_unpublished(self):
        manifest=build()
        self.assertEqual(manifest['unit_count'],25)
        self.assertFalse(manifest['published'])
        ids=set(); source_ids=set(); total_practice=0
        for index in range(1,26):
            lesson=json.loads((OUT/f'n4-25-u{index:03}.json').read_text(encoding='utf-8'))
            self.assertEqual(lesson['status'],'draft_not_available_to_learners')
            self.assertNotIn(lesson['unit_id'],ids);ids.add(lesson['unit_id'])
            self.assertGreater(len(lesson['vocabulary']),0)
            self.assertGreater(len(lesson['grammar']),0)
            self.assertTrue(lesson['learning_objective_vi'])
            featured=lesson['featured_grammar']
            self.assertIn(featured['source_item_id'],{row['source_item_id'] for row in lesson['grammar']})
            self.assertTrue(all(featured[key] for key in ('formation_vi','meaning_vi','tip_vi','example_ja','example_vi')))
            self.assertNotIn('（　）',featured['example_ja'])
            self.assertEqual(featured['review_status'],'assistant_edited_requires_teacher_review')
            self.assertEqual(len(lesson['context_vocabulary']),2)
            for word in lesson['context_vocabulary']:
                self.assertTrue(all(word[key] for key in ('word','reading','meaning_vi')))
                self.assertEqual(word['review_status'],'assistant_draft_requires_teacher_review')
                self.assertEqual(bool(word['source_item_ids']),word['provenance']=='assistant_authored_with_corpus_match')
            for item in lesson['vocabulary']+lesson['grammar']:
                self.assertNotIn(item['source_item_id'],source_ids)
                source_ids.add(item['source_item_id'])
                self.assertIn(item['review_status'],{'pending','assistant_authored_requires_teacher_review','assistant_draft_requires_teacher_review'})
                if 'vocabulary_note' in item:
                    note=item['vocabulary_note']
                    self.assertTrue(all(note[key] for key in ('meaning_vi','usage_vi','example_ja','example_vi')))
                if 'meaning_draft' in item:
                    self.assertEqual(item['translation_vi'],item['meaning_draft']['meaning_vi'])
                    self.assertEqual(item['meaning_draft']['review_status'],'assistant_draft_requires_teacher_review')
            self.assertEqual(len(lesson['practice']),4)
            self.assertTrue(all(item['review_status']=='pending' for item in lesson['practice']))
            total_practice+=len(lesson['practice'])
        self.assertEqual(total_practice,manifest['authored_practice_items'])
        self.assertEqual(manifest['featured_grammar_notes'],25)
        self.assertEqual(manifest['vocab_with_vietnamese_notes'],36)
        self.assertEqual(manifest['vocab_with_meaning_drafts'],75)
        self.assertEqual(manifest['context_vocabulary_entries'],50)
        self.assertEqual(len(source_ids),manifest['vocab_source_items']+manifest['grammar_source_items'])
