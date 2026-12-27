"""Compares a recognized reading with the subtitle, sound by sound."""
from dataclasses import dataclass
from difflib import SequenceMatcher
import re
import unicodedata

from pydantic import BaseModel

from .japanese_reading import _jp_mora_split, _reading_parts


_KANA = re.compile(r"[\u3041-\u309f\u30a0-\u30ff]+")
_SMALL = set("ぁぃぅぇぉっゃゅょァィゥェォッャュョ")


class TextMark(BaseModel):
    text: str
    correct: bool


@dataclass(frozen=True)
class ReadingComparison:
    score: int
    reference: list[TextMark]
    recognized: list[TextMark]


def _pieces(text: str) -> tuple[list[str], list[tuple[str, set[int]]]]:
    """The moras of a text, and which of them each written piece stands for.

    Words with kanji stay whole; kana words are cut into single characters.
    """
    moras: list[str] = []
    pieces: list[tuple[str, set[int]]] = []

    def read(reading: str) -> set[int]:
        places = set()
        for char in reading:
            # Same cutting as _jp_mora_split, which gives the score.
            if char in _SMALL and moras:
                moras[-1] += char
            else:
                moras.extend(_jp_mora_split(char))
                if not _jp_mora_split(char):
                    continue
            places.add(len(moras) - 1)
        return places

    # Line by line: pykakasi repeats the punctuation before a line break.
    for number, line in enumerate(text.splitlines()):
        if number:
            pieces.append(("\n", set()))
        for written, reading in _reading_parts(line):
            reading = unicodedata.normalize("NFKC", reading)
            if _KANA.fullmatch(written) and len(written) == len(reading):
                pieces.extend((char, read(sound)) for char, sound in zip(written, reading))
            else:
                pieces.append((written, read(reading)))
    return moras, pieces


def _marks(pieces: list[tuple[str, set[int]]], matched: set[int]) -> list[TextMark]:
    marks: list[TextMark] = []
    for text, places in pieces:
        correct = places <= matched
        if marks and marks[-1].correct == correct:
            marks[-1].text += text
        else:
            marks.append(TextMark(text=text, correct=correct))
    return marks


def compare_reading(reference: str, recognized: str) -> ReadingComparison | None:
    """None when one of the texts has no sounds to compare."""
    expected, reference_pieces = _pieces(reference)
    actual, recognized_pieces = _pieces(recognized)
    if not expected or not actual:
        return None
    matcher = SequenceMatcher(None, expected, actual, autojunk=False)
    in_reference: set[int] = set()
    in_recognized: set[int] = set()
    for block in matcher.get_matching_blocks():
        in_reference.update(range(block.a, block.a + block.size))
        in_recognized.update(range(block.b, block.b + block.size))
    return ReadingComparison(
        score=round(100 * matcher.ratio()),
        reference=_marks(reference_pieces, in_reference),
        recognized=_marks(recognized_pieces, in_recognized),
    )
