"""The words misread in a YouTube check, sentence by sentence."""
import re

from .furigana import KANJI, hiragana, tokenizer
from .youtube_check_marks import TextMark


_SENTENCE = re.compile(r"[^。！？!?\n]+[。！？!?]*")
# Endings belong to the word before them: 行き + まし + た.
_ENDINGS = ("助動詞", "助詞,接続助詞", "動詞,非自立", "動詞,接尾", "名詞,接尾")
_NOT_WORDS = ("助詞", "助動詞", "記号", "フィラー", "その他", "名詞,数")


def _words(sentence: str) -> list[tuple[int, str, str]]:
    """Each word with its place and reading; particles and signs are left out."""
    words: list[list] = []
    end = 0
    open_word = False
    for token in tokenizer().tokenize(sentence):
        start = sentence.find(token.surface, end)
        if start < 0:
            return []
        kind = token.part_of_speech
        reading = "" if token.reading == "*" else hiragana(token.reading)
        joins = open_word and start == end
        end = start + len(token.surface)
        if joins and (
            kind.startswith(_ENDINGS[2:]) or words[-1][3] and kind.startswith(_ENDINGS[:2])
        ):
            words[-1][2] = words[-1][2] and reading and words[-1][2] + reading
            words[-1][1] += token.surface
        elif kind.startswith(_NOT_WORDS):
            open_word = False
        else:
            words.append([start, token.surface, reading, kind.startswith(("動詞", "形容詞"))])
            open_word = True
    return [(start, word, reading) for start, word, reading, _ in words]


def sentence_readings(marks: list[TextMark]) -> list[dict]:
    """Every sentence that was mostly read well, with the words that were not.

    Where half a sentence or more is wrong, single words say little, so it is
    left out.
    """
    text = "".join(mark.text for mark in marks)
    correct = [mark.correct for mark in marks for _ in mark.text]
    result = []
    for match in _SENTENCE.finditer(text):
        sentence = match.group().strip()
        offset = match.start() + match.group().find(sentence)
        letters = [place for place, char in enumerate(sentence) if char.isalnum()]
        wrong = {place for place in letters if not correct[offset + place]}
        if not letters or len(wrong) * 2 >= len(letters):
            continue
        result.append({
            "sentence": sentence,
            "wrong": [
                {"word": word, "reading": reading}
                for start, word, reading in _words(sentence)
                if len(word) > 1 or KANJI.search(word)
                if wrong.intersection(range(start, start + len(word)))
            ] if wrong else [],
        })
    return result
