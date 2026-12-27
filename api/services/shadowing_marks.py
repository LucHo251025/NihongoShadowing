"""Which parts of the sentence Azure says were misread or left out."""
from .youtube_check_marks import TextMark


def marks_from_assessment(sentence: str, words: list[dict]) -> list[TextMark] | None:
    """None when Azure's words cannot be found in the sentence, such as 3 for 三."""
    marks: list[TextMark] = []

    def add(text: str, correct: bool) -> None:
        if not text:
            return
        if marks and marks[-1].correct == correct:
            marks[-1].text += text
        else:
            marks.append(TextMark(text=text, correct=correct))

    end = 0
    for word in words:
        error = word.get("PronunciationAssessment", {}).get("ErrorType", "None")
        if error == "Insertion":  # said, but not in the sentence
            continue
        start = sentence.find(word["Word"], end)
        if start < 0 or any(char.isalnum() for char in sentence[end:start]):
            return None
        add(sentence[end:start], True)
        end = start + len(word["Word"])
        add(sentence[start:end], error not in ("Omission", "Mispronunciation"))
    if not end or any(char.isalnum() for char in sentence[end:]):
        return None
    add(sentence[end:], True)
    return marks


def wrong_words(marks: list[TextMark]) -> list[str]:
    return [mark.text for mark in marks if not mark.correct]
