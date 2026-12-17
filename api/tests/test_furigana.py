import unittest
from copy import deepcopy
from api.services.furigana import annotate_text, ruby_parts, should_show, with_furigana


class FuriganaTests(unittest.TestCase):
    def test_reading_quiz_does_not_reveal_its_answer_as_furigana(self):
        sentence = '「予定」'
        payload = {'questions': [
            {'jlpt_item_type':'kanji_reading','sentence_ja':sentence,
             'options':[{'id':'a','text':'よてい'}]},
            {'jlpt_item_type':'sentential_grammar','sentence_ja':'予定を教えてください。'},
        ]}
        result = with_furigana(payload,'N4')['furigana']['texts']
        self.assertEqual(result[sentence],[{'text':sentence}])
        self.assertTrue(any(p.get('reading') for p in result['予定を教えてください。']))
    def test_n5_n4_show_all_readable_kanji_n3_only_shows_n3_vocabulary(self):
        text = '学生は情報を読みます。経済を勉強します。'
        for level in ['N5', 'N4']:
            parts = annotate_text(text, level)
            self.assertEqual(''.join(p['text'] for p in parts), text)
            words = {p['text'] for p in parts if p.get('reading')}
            self.assertTrue({'学生','情報','読','経済','勉強'} <= words)
        parts = annotate_text(text, 'N3')
        self.assertEqual(''.join(p['text'] for p in parts), text)
        self.assertEqual([(p['text'],p['reading']) for p in parts if p.get('reading')], [('情報','じょうほう')])
        self.assertTrue(should_show('N3','N3'))
        for word_level in ['N5','N4','N2','N1',None]:
            self.assertFalse(should_show('N3',word_level))

    def test_okurigana_kana_and_whitespace_preserve_original_text(self):
        parts = ruby_parts('取り扱う','とりあつかう','N3')
        self.assertEqual([p['reading'] for p in parts if 'reading' in p], ['と','あつか'])
        for text in ['食べました。',' お母さん\n学校へ 行きます。','（　）です。','カメラとノート']:
            parts = annotate_text(text,'N5')
            self.assertEqual(''.join(p['text'] for p in parts),text)
            self.assertTrue(all(p['reading'] for p in parts if 'reading' in p))
        self.assertFalse(any(p.get('reading') for p in annotate_text('カメラとノート','N5')))

    def test_homographs_and_explicit_flashcard_reading(self):
        # きょう is N5; こんにち is a distinct N3 reading of the same spelling.
        self.assertFalse(any(p.get('reading') for p in annotate_text('今日は学生です。','N3')))
        payload = {'items':[{'kind':'vocab','level':'N3','source':{'word':'今日','reading':'こんにち'}}]}
        before = deepcopy(payload)
        result = with_furigana(payload,'N3')
        self.assertEqual(result['furigana']['texts']['今日'][0]['reading'],'こんにち')
        self.assertEqual(payload,before)

    def test_annotations_contain_only_public_payload_text(self):
        public = {'sentence_ja':'学生は（　）です。','options':[{'id':'a','text':'情報'},{'id':'b','text':'本'}]}
        result = with_furigana(public,'N3')
        self.assertEqual(set(result['furigana']['texts']), {'学生は（　）です。','情報','本'})
        self.assertNotIn('accepted_answers',result)
        self.assertNotIn('explanation_vi',result)


if __name__ == '__main__': unittest.main()
