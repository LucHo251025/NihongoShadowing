"""Local Vietnamese vocabulary notes, revealed only after answer submission."""
from functools import lru_cache
import json
from pathlib import Path
import re

from ..models.curriculum import CurriculumItem

BLANK = re.compile(r'（[\s＿_]*）')


@lru_cache(maxsize=1)
def _reviewed_reasons():
    path = Path(__file__).resolve().parents[1] / 'data/n5_unit3_vocabulary_reasons.json'
    return json.loads(path.read_text(encoding='utf-8'))


def _vocabulary_explanation(exercise, feedback, notes):
    content = exercise.content
    answers = feedback.get('accepted_answers') or []
    if not answers or exercise.stage != 'vocab_test':
        return {}

    sentence = content.get('sentence_ja', '')
    answer = answers[0]
    reason = _reviewed_reasons().get(content.get('exercise_id'))
    explanation = content.get('explanation_vi') or feedback.get('explanation_vi') or ''
    if not reason and '読み方' in sentence:
        reason = f'Câu hỏi 「読み方はどれですか」 yêu cầu chọn cách đọc. 「{answer}」 là cách đọc của từ được hỏi.'
    if not reason and 'Nghĩa nguồn (Anh)' not in explanation and 'Nghĩa tiếng Anh' not in explanation:
        reason = explanation.strip()
    if not reason and notes:
        note = next((item for item in notes if item.get('word') == answer), notes[0])
        if note.get('meaning_vi'):
            reason = f'Đáp án trong bài là 「{answer}」, nghĩa là “{note["meaning_vi"]}”. Xem câu đã điền bên dưới để đối chiếu ngữ cảnh.'

    result = {'vocabulary_reason_vi': reason} if reason else {}
    if content.get('type') == 'multiple_choice_cloze' and len(BLANK.findall(sentence)) == 1:
        result['completed_sentence_ja'] = BLANK.sub(lambda _: answer, sentence, count=1)
    return result


def vocabulary_notes(db, exercise):
    if exercise is None:
        return []
    notes=[]
    for key in exercise.content.get('target_item_ids',[]):
        item=db.get(CurriculumItem,key)
        if item and item.content.get('kind')=='vocab':
            profile=item.content.get('vocabulary_note')
            if profile:
                notes.append(dict(profile))
    return notes


def localized_feedback(db, exercise, feedback):
    """Enrich historical responses on read; keep scores and stored attempts intact."""
    result=dict(feedback)
    notes=vocabulary_notes(db,exercise)
    if notes:
        result['vocabulary_notes']=notes
        explanation=result.get('explanation_vi') or ''
        if ('Nghĩa nguồn (Anh)' in explanation or 'Nghĩa tiếng Anh' in explanation
                or not explanation.strip()):
            result['explanation_vi']='\n'.join(
                f"{n['word']} ({n['reading']} · {n['romaji']}): {n['meaning_vi']}." for n in notes)
    if exercise is not None:
        result.update(_vocabulary_explanation(exercise, result, notes))
    return result
