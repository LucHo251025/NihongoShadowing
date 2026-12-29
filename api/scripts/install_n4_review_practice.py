"""Install an explicitly edited, local N4 model-output practice unit."""
from copy import deepcopy
import hashlib
import json

from sqlalchemy.orm import Session

from ..database import engine
from ..models.curriculum import CurriculumExercise, CurriculumItem, CurriculumUnit

UNIT = 'n4-reviewed-practice-v1'
RUN = 'gen-7c4579b175f9d977d219e0e516c4b74811645d10'

# Each entry is a human-readable editorial revision of one identifiable draft.
REVISIONS = [
    ('grammar:to-omou', 'grammar_test', 'Chọn mẫu diễn tả ý kiến của người nói.', '彼はお父さんを尊敬している（　）。', ['と思う', 'から', 'まで', 'ながら'], 0, '〜と思う diễn tả suy nghĩ hoặc ý kiến: Tôi nghĩ anh ấy kính trọng cha mình.', 'Tôi nghĩ anh ấy kính trọng cha mình.'),
    ('grammar:tame-ni', 'grammar_test', 'Chọn mẫu diễn tả mục đích.', '日本語を話す（　）、毎日練習しています。', ['ために', 'までに', 'のに', 'ので'], 0, 'V thể từ điển + ために diễn tả mục đích: Tôi luyện tập mỗi ngày để nói tiếng Nhật.', 'Tôi luyện tập mỗi ngày để nói tiếng Nhật.'),
    ('grammar:nara', 'grammar_test', 'Chọn mẫu nêu điều kiện để đưa ra lời khuyên.', '京都へ行く（　）、秋がおすすめです。', ['なら', 'まで', 'だけ', 'ほど'], 0, '〜なら nêu giả định làm cơ sở cho lời khuyên: Nếu bạn đi Kyoto, tôi gợi ý mùa thu.', 'Nếu bạn đi Kyoto, tôi gợi ý mùa thu.'),
    ('grammar:nado', 'grammar_test', 'Chọn từ có nghĩa “vân vân”.', '机の上に本やノート（　）があります。', ['など', 'だけ', 'しか', 'まで'], 0, 'NやNなど liệt kê ví dụ và hàm ý còn những thứ khác.', 'Trên bàn có sách, vở và những thứ tương tự.'),
    ('vocab:34071d7901', 'vocab_test', 'Chọn cách đọc của từ.', '代わり（　）', ['かわり', 'はがく', 'うけん', 'さわる'], 0, '代わり đọc là かわり, nghĩa là sự thay thế.', None),
    ('vocab:aac669551b', 'vocab_test', 'Chọn cách đọc của từ.', '答え（　）', ['こたえ', 'かんこう', 'けいじょう', 'しゅうび'], 0, '答え đọc là こたえ, nghĩa là câu trả lời.', None),
    ('vocab:a70d257a61', 'vocab_test', 'Chọn cách đọc của từ.', '空気（　）', ['くうき', 'けいり', 'はいし', 'かんじ'], 0, '空気 đọc là くうき, nghĩa là không khí.', None),
    ('vocab:f17fa2d7e1', 'vocab_test', 'Chọn cách đọc của từ.', '子（　）', ['こ', 'な', 'に', 'す'], 0, '子 đọc là こ, nghĩa là đứa trẻ.', None),
]

VOCAB = {
    'vocab:34071d7901': ('代わり', 'sự thay thế', '私の代わりに友達が行きます。', 'Bạn tôi đi thay tôi.'),
    'vocab:aac669551b': ('答え', 'câu trả lời', '答えを教えてください。', 'Hãy cho tôi biết câu trả lời.'),
    'vocab:a70d257a61': ('空気', 'không khí', '山の空気はきれいです。', 'Không khí trên núi trong lành.'),
    'vocab:f17fa2d7e1': ('子', 'đứa trẻ', 'あの子は元気です。', 'Đứa trẻ kia khỏe mạnh.'),
}
GRAMMAR = {
    'grammar:to-omou': ('Tôi nghĩ rằng…', 'Thể thông thường + と思う', '彼は来ると思います。', 'Tôi nghĩ anh ấy sẽ đến.'),
    'grammar:tame-ni': ('Để, nhằm mục đích', 'V thể từ điển / Nの + ために', '日本語を話すために練習します。', 'Tôi luyện tập để nói tiếng Nhật.'),
    'grammar:nara': ('Nếu, trong trường hợp', 'Thể thông thường / N + なら', '京都へ行くなら、秋がおすすめです。', 'Nếu đi Kyoto, tôi gợi ý mùa thu.'),
    'grammar:nado': ('Vân vân, chẳng hạn', 'N + など', '本やノートなどがあります。', 'Có sách, vở và những thứ tương tự.'),
}


def install(db, dry_run=False):
    drafts = db.query(CurriculumExercise).filter_by(stage='generated_draft').all()
    source = {}
    for draft in drafts:
        c = draft.content
        if c.get('generation_run_id') == RUN and len(c.get('target_item_ids', [])) == 1:
            key = c['target_item_ids'][0]
            if key in {row[0] for row in REVISIONS}:
                if key in source:
                    raise ValueError('Ambiguous model draft: ' + key)
                source[key] = draft
    if set(source) != {row[0] for row in REVISIONS}:
        raise ValueError('All eight original model drafts must exist')
    items, exercises = [], []
    for index, (original, stage, prompt, sentence, options, answer, explanation, translation) in enumerate(REVISIONS):
        target = db.get(CurriculumItem, original)
        if not target or target.content.get('level') != 'N4':
            raise ValueError('Missing N4 learning target: ' + original)
        key = f'{original.split(":")[0]}:{UNIT}:{index}'
        item = deepcopy(target.content)
        item.update(item_id=key, unit_id=UNIT, source_item_id=original, meaning_language='vi')
        if original in VOCAB:
            word, meaning, example, vi = VOCAB[original]
            item['source']['word'] = word
            item['translation_vi'] = meaning
            item['vocabulary_note'] = dict(word=word, reading=item['source']['reading'], romaji=item['source'].get('romaji', ''), meaning_vi=meaning, usage_vi=meaning, example=dict(ja=example, vi=vi))
        else:
            meaning, formation, example, vi = GRAMMAR[original]
            item.update(translation_vi=meaning, explanation_vi=meaning, lesson=dict(meaning_vi=meaning, formation_vi=formation, tip_vi=explanation, examples=[dict(ja=example, vi=vi)]))
        items.append(CurriculumItem(id=key, unit_id=UNIT, content=item))
        # Rotate answers so the model's repeated D slot is not preserved.
        shift = index % 4
        order = list(range(4))[shift:] + list(range(4))[:shift]
        opts = [dict(id=chr(97+n), text=options[i]) for n, i in enumerate(order)]
        correct = chr(97+order.index(answer))
        eid = f'{UNIT}:reviewed-{index}'
        content = dict(exercise_id=eid, unit_id=UNIT, stage=stage, type='multiple_choice_cloze', prompt=prompt,
                       sentence_ja=sentence, options=opts, accepted_answers=[correct], explanation_vi=explanation,
                       target_item_ids=[key], jlpt_item_type=source[original].content['jlpt_item_type'],
                       provenance='assistant_editor_corrected_model_output', source_draft_id=source[original].id,
                       generation_run_id=RUN, review_status='assistant_reviewed_for_local_testing', official_exam=False)
        if translation:
            content['translation_vi'] = translation
        exercises.append(CurriculumExercise(id=eid, unit_id=UNIT, stage=stage, content=content))
    # A small authored application exercise completes the standard lesson flow.
    grammar_key = items[1].id
    eid = f'{UNIT}:integration'
    content = dict(exercise_id=eid, unit_id=UNIT, stage='integration', type='multiple_choice_cloze',
                   prompt='Chọn mẫu diễn tả mục đích.', sentence_ja='日本へ行く（　）、日本語を勉強しています。',
                   translation_vi='Tôi học tiếng Nhật để đi Nhật.', options=[dict(id='a',text='ために'),dict(id='b',text='だけ'),dict(id='c',text='しか'),dict(id='d',text='まで')],
                   accepted_answers=['a'], explanation_vi='行くために diễn tả mục đích đi Nhật.', target_item_ids=[grammar_key], provenance='assistant_authored_supplement')
    exercises.append(CurriculumExercise(id=eid, unit_id=UNIT, stage='integration', content=content))
    unit_content = dict(unit_id=UNIT,level='N4',sequence=0,title_vi='Học thử 8 câu N4 đã chỉnh sửa',title_ja='N4 練習',
                        objective_vi='Ôn 4 từ và 4 mẫu ngữ pháp qua các câu hỏi đã chỉnh sửa.',status='published_editorial',lesson_kind='thematic',
                        prerequisite_unit_ids=[],vocab_ids=[i.id for i in items if i.content['kind']=='vocab'],
                        grammar_ids=[i.id for i in items if i.content['kind']=='grammar'],kanji_ids=[],integration_target_ids=[grammar_key],
                        active_exercise_ids=[e.id for e in exercises],stage_order=['flashcards','vocab_test','grammar_lesson','grammar_test','integration'],
                        shadowing=dict(status='deferred',script=[],audio_path=None),review_note='Bản chỉnh sửa để thử nghiệm cục bộ; chưa có xác nhận của giáo viên tiếng Nhật.')
    existing = db.get(CurriculumUnit, UNIT)
    if existing:
        if existing.content != unit_content:
            raise ValueError('Practice unit already exists with different content')
        return {'unit_id': UNIT, 'created': False, 'reviewed_questions': 8}
    if not dry_run:
        db.add(CurriculumUnit(id=UNIT,content=unit_content))
        db.flush()
        db.add_all(items + exercises)
        db.commit()
    return {'unit_id': UNIT, 'created': not dry_run, 'reviewed_questions': 8, 'supplemental_questions': 1, 'dry_run': dry_run}


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--dry-run',action='store_true')
    args = parser.parse_args()
    if engine.url.database != 'nihongo_demo' or engine.url.host not in ('localhost','127.0.0.1','::1'):
        raise ValueError('Local nihongo_demo database required')
    with Session(engine) as db:
        print(json.dumps(install(db, args.dry_run), ensure_ascii=True))
