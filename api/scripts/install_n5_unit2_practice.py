"""Install Unit 2 dialogue practice and spaced review variants."""
import json
from sqlalchemy.orm import Session

from ..database import engine
from ..models.curriculum import CurriculumExercise, CurriculumItem, CurriculumUnit
from ..services.curriculum_service import exercises

UNIT = 'n5-25-u002'
POSSESSION = 'grammar:no'
PRONOUN = 'grammar:kore-sore-are-dore'
DETERMINER = 'grammar:kono-sono-ano-dono'
NAMING = 'grammar:to-iu-named'


def options(*words):
    return [{'id': key, 'text': word} for key, word in zip('abcd', words)]


PASSAGE = {
    'type': 'passage_cloze',
    'prompt': 'Đọc hội thoại rồi chọn đáp án cho cả hai chỗ trống. B cầm quyển vở, A ở xa quyển vở.',
    'sentence_ja': 'B：これは田中さんのノートですか。\nA：はい、①（　）は田中さん②（　）ノートです。',
    'blanks': [
        {'options': options('これ', 'それ', 'この', 'その')},
        {'options': options('は', 'か', 'の', 'です')},
    ],
    'accepted_answers': [json.dumps(['b', 'c'])],
    'target_item_ids': [PRONOUN, POSSESSION],
    'blank_target_ids': [PRONOUN, POSSESSION],
    'explanation_vi': '① それ chỉ quyển vở ở gần B, xa A. ② の nối người sở hữu 田中さん với đồ vật ノート.',
}

REVIEW = [
    (POSSESSION, 'これはアン（　）本です。', ('は', 'の', 'か', 'です'), 'b', 'の nối アン với đồ vật 本.'),
    (NAMING, 'アン（　）名前です。', ('それ', 'という', 'その', 'あれ'), 'b', 'Aという名前: tên gọi là A.'),
]

SPEAKING_WORDS = {'かばん': 'cặp', '本': 'quyển sách', 'ノート': 'quyển vở', 'ペン': 'bút'}


def install(db):
    unit = db.get(CurriculumUnit, UNIT)
    if unit is None:
        raise ValueError('Cần nhập lộ trình N5 trước')
    if not set(PASSAGE['target_item_ids'] + [entry[0] for entry in REVIEW]) <= set(unit.content['grammar_ids']):
        raise ValueError('Unit 2 thiếu mục ngữ pháp cần thiết')

    lesson_questions = [('integration', {**PASSAGE, 'lesson_priority': 1000})]
    for target, sentence, choices, answer, explanation in REVIEW:
        lesson_questions.append(('grammar_review', {
            'type': 'multiple_choice_cloze',
            'prompt': 'Chọn mẫu ngữ pháp phù hợp.',
            'sentence_ja': sentence,
            'options': options(*choices),
            'accepted_answers': [answer],
            'explanation_vi': explanation,
            'target_item_ids': [target],
        }))
    lesson_questions.extend([
        ('grammar_review', {
            'type': 'passage_cloze',
            'prompt': 'B cầm bút, A ở xa. Đọc hội thoại rồi điền vào chỗ trống.',
            'sentence_ja': 'B：これはアンさんのペンですか。\nA：はい、①（　）はアンさんのペンです。',
            'blanks': [{'options': options('あれ', 'それ', 'これ', 'その')}],
            'accepted_answers': [json.dumps(['b'])],
            'explanation_vi': 'A dùng それ vì cây bút ở gần B. その cần đi kèm danh từ.',
            'target_item_ids': [PRONOUN],
        }),
        ('grammar_review', {
            'type': 'star_order',
            'prompt': 'Xếp các mảnh thành câu “Quyển vở này là của tôi”.',
            'prefix': '', 'suffix': '。', 'star_index': 1,
            'options': options('私のです', 'ノート', 'は', 'この'),
            'accepted_answers': [json.dumps(['d', 'b', 'c', 'a'])],
            'explanation_vi': 'この đứng trước ノート; は đánh dấu chủ đề của câu.',
            'target_item_ids': [DETERMINER],
        }),
    ])

    ids = []
    for index, (stage, content) in enumerate(lesson_questions):
        key = f'{UNIT}:kaiwa-v1:{index}'
        payload = dict(content, exercise_id=key, unit_id=UNIT, stage=stage)
        current = db.get(CurriculumExercise, key)
        if current and (current.content != payload or current.stage != stage or current.unit_id != UNIT):
            raise ValueError(f'Câu hỏi đã có nội dung khác: {key}')
        if current is None:
            db.add(CurriculumExercise(id=key, unit_id=UNIT, stage=stage, content=payload))
        ids.append(key)

    content = dict(unit.content)
    active = content.get('active_exercise_ids')
    if active is None:
        active = [q.id for stage in ['vocab_test', 'grammar_test', 'integration']
                  for q in exercises(db, UNIT, stage)]
    content['active_exercise_ids'] = list(dict.fromkeys([*active, *ids]))

    possession = db.query(CurriculumItem).filter_by(unit_id=UNIT, id=POSSESSION).one()
    lesson = dict(possession.content.get('lesson', {}))
    lesson.setdefault('meaning_vi', 'Dùng の để nối người sở hữu với đồ vật.')
    lesson.setdefault('formation_vi', 'Người sở hữu + の + đồ vật')
    lesson['examples'] = [
        {'ja': 'これはだれのかばんですか。', 'vi': 'Đây là cặp của ai?'},
        {'ja': '私のかばんです。', 'vi': 'Đây là cặp của tôi.'},
    ]
    possession.content = {**possession.content, 'lesson': lesson}
    unit_words = {item.content.get('source', {}).get('word'): item.id
                  for item in db.query(CurriculumItem).filter_by(unit_id=UNIT)
                  if item.content.get('kind') == 'vocab'}
    content['speaking_practice'] = {
        'objective_vi': 'Hỏi và trả lời đồ vật này của ai.',
        'cards': [
            {'item_id': unit_words[word], 'question_ja': f'これはだれの{word}ですか。',
             'cue_vi': f'{meaning.capitalize()} của tôi', 'model_ja': f'私の{word}です。'}
            for word, meaning in SPEAKING_WORDS.items()
        ],
    }
    unit.content = content
    db.commit()
    return len(lesson_questions)


if __name__ == '__main__':
    with Session(engine) as session:
        print(f'Unit 2: installed {install(session)} practice exercises')
