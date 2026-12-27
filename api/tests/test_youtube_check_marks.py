import unittest

from api.routers.evaluation import _jp_mora_split
from api.services.youtube_check_marks import _pieces, compare_reading


SENTENCE = "明日は早く起きて、学校へ行きます。"


def shown(marks):
    return "".join(mark.text if mark.correct else f"[{mark.text}]" for mark in marks)


class YoutubeCheckMarksTests(unittest.TestCase):
    def check(self, reference, recognized, expected_reference, expected_recognized):
        result = compare_reading(reference, recognized)
        self.assertEqual(shown(result.reference), expected_reference)
        self.assertEqual(shown(result.recognized), expected_recognized)
        return result

    def test_marks_the_word_that_was_replaced(self):
        result = self.check(
            SENTENCE, "明日は早く起きて病院へ行きます。",
            "明日は早く起きて、[学校]へ行きます。", "明日は早く起きて[病院]へ行きます。",
        )
        self.assertEqual(result.score, 86)

    def test_marks_single_particles(self):
        self.check(
            SENTENCE, "明日が早く起きて、学校に行きます。",
            "明日[は]早く起きて、学校[へ]行きます。", "明日[が]早く起きて、学校[に]行きます。",
        )

    def test_marks_what_was_left_out_or_added(self):
        self.check(SENTENCE, "明日は早く起きて。", "明日は早く起きて、[学校へ行きます]。", "明日は早く起きて。")
        self.check("私も行きたい", "私も私も行きたい", "私も行きたい", "[私も]私も行きたい")

    def test_another_spelling_of_the_same_reading_is_correct(self):
        result = self.check(
            SENTENCE, "あしたははやくおきてがっこうへいきます",
            SENTENCE, "あしたははやくおきてがっこうへいきます",
        )
        self.assertEqual(result.score, 100)

    def test_pieces_have_the_same_sounds_as_the_score(self):
        for text in (SENTENCE, "ちょっと待って！", "コーヒーを3杯、ﾀﾞﾒですか？", "ABC ok", "ゃあ",
                     "一つ目！\n何を食べますか？\n最近、\n「卵」。"):
            with self.subTest(text):
                moras, pieces = _pieces(text)
                self.assertEqual(moras, _jp_mora_split(text))
                self.assertEqual("".join(piece for piece, _ in pieces), text)

    def test_text_without_sounds_is_not_compared(self):
        self.assertIsNone(compare_reading("。", "はい"))


if __name__ == "__main__":
    unittest.main()
