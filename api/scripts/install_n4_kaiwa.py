"""Build an introductory N4 conversation course without changing source units.

The lessons are editorial teaching material. Verified model questions may be
attached separately after language review. The training run is recorded as
evidence, never presented as proof of learning effectiveness.
"""
import argparse
from copy import deepcopy
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumGenerationRun

DATA = Path(__file__).resolve().parents[1] / 'data'
LESSONS = DATA / 'n4_kaiwa_lessons.json'
RELEASE = 'n4-kaiwa-v1'


def source_items():
    with ZipFile(DATA / 'curriculum_dataset.zip') as archive:
        return [json.loads(line) for line in archive.read('items.jsonl').decode().splitlines()]


def build():
    release = json.loads(LESSONS.read_text(encoding='utf-8'))
    corpus = source_items()
    by_word = {}
    by_grammar = {i['source']['id']: i for i in corpus if i['kind'] == 'grammar' and i['level'] == 'N4'}
    for item in corpus:
        if item['kind'] == 'vocab' and item['level'] == 'N4':
            for word in [item['source']['word'], *item['source'].get('other_forms', [])]:
                by_word[word] = item
    units, items, exercises = [], [], []
    for index, lesson in enumerate(release['lessons'], 1):
        uid = f'n4-kaiwa-u{index:03}'
        vocab_ids, grammar_ids, ids = [], [], []
        targets = {}

        def exercise(stage, tag, content):
            eid = f'{uid}:{tag}'
            payload = dict(content, exercise_id=eid, unit_id=uid, stage=stage,
                           editorial_release_id=RELEASE, provenance='assistant_authored',
                           official_exam=False, answer_visibility='server_only')
            exercises.append((eid, uid, stage, payload))
            ids.append(eid)

        def choice(stage, tag, target_ids, sentence, answers, correct, prompt, explanation):
            if len(answers) != 4 or len(set(answers)) != 4 or correct not in range(4):
                raise ValueError(f'Invalid choices: {uid}:{tag}')
            # Rotate the answer slot to avoid predictable answer positions.
            pairs = list(enumerate(answers))
            shift = int(hashlib.sha256((uid+tag).encode()).hexdigest()[:2], 16) % 4
            pairs = pairs[shift:] + pairs[:shift]
            options = [dict(id=k, text=v) for k, (_, v) in zip('abcd', pairs)]
            answer = next(k for k, (original, _) in zip('abcd', pairs) if original == correct)
            exercise(stage, tag, dict(type='multiple_choice_cloze', target_item_ids=target_ids,
                prompt=prompt, sentence_ja=sentence, options=options,
                accepted_answers=[answer], explanation_vi=explanation,
                jlpt_item_type='kanji_reading' if tag.startswith('reading-') else
                    'contextual_vocabulary' if stage == 'vocab_test' else 'sentential_grammar'))

        for n, (word, meaning, example, translation, tip) in enumerate(lesson['words']):
            source = by_word[word]  # Fail on an unverified or out-of-level target.
            key = f'vocab:{uid}:{n}'
            targets[word] = key
            vocab_ids.append(key)
            item = deepcopy(source)
            item.update(item_id=key, unit_id=uid, source_item_id=source['item_id'],
                translation_vi=meaning, meaning_language='vi', review_source='assistant_editorial_review')
            item['source']['word'] = word
            item['vocabulary_note'] = dict(word=word, reading=source['source']['reading'],
                romaji=source['source']['romaji'], meaning_vi=meaning, usage_vi=tip,
                example=dict(ja=example, vi=translation))
            items.append((key, uid, item))
            others = [r for r in lesson['words'] if r[0] != word][:3]
            choice('vocab_test', f'meaning-{n}', [key], f'「{word}」',
                [meaning] + [r[1] for r in others], 0, 'Chọn nghĩa tiếng Việt của từ.',
                f'「{word}」đọc là {source["source"]["reading"]}, nghĩa là “{meaning}”. {tip}')
            readings = [by_word[r[0]]['source']['reading'] for r in others]
            choice('vocab_test', f'reading-{n}', [key], f'「{word}」',
                [source['source']['reading']] + readings, 0, 'Chọn cách đọc của từ.',
                f'Cách đọc của 「{word}」 là {source["source"]["reading"]}. {tip}')
            if n < 3:
                if word not in example:
                    raise ValueError('Authored example must use its target word')
                choice('vocab_test', f'context-{n}', [key], example.replace(word, '（　）', 1),
                    [word] + [r[0] for r in others], 0,
                    'Chọn từ theo nghĩa câu “' + translation + '”',
                    f'Điền 「{word}」. Câu hoàn chỉnh là {example} Nghĩa là {translation}')

        for n, row in enumerate(lesson['grammar']):
            slug, meaning, formation, example, translation, sentence, answers, correct, prompt, tip = row
            source = by_grammar[slug]
            key = f'grammar:{uid}:{slug}'
            grammar_ids.append(key)
            item = deepcopy(source)
            item.update(item_id=key, unit_id=uid, source_item_id=source['item_id'],
                explanation_vi=meaning, review_source='assistant_editorial_review',
                lesson=dict(meaning_vi=meaning, formation_vi=formation, tip_vi=tip,
                            examples=[dict(ja=example, vi=translation)]))
            items.append((key, uid, item))
            choice('grammar_test', f'grammar-{n}', [key], sentence, answers, correct, prompt, tip)

        # Recall the two grammar points in short, explicitly guided turns.
        exercise('integration', 'dialogue', dict(
            type='passage_cloze',
            prompt='Hoàn thành hai lượt đáp. ' + ' '.join(
                f'{n+1}. {r[8]}' for n, r in enumerate(lesson['grammar'])),
            sentence_ja='\n'.join(f'{n+1}. {r[5]}' for n, r in enumerate(lesson['grammar'])),
            blanks=[dict(options=[dict(id=k, text=v) for k, v in zip('abcd', r[6])])
                    for r in lesson['grammar']],
            target_item_ids=grammar_ids, blank_target_ids=grammar_ids,
            accepted_answers=[json.dumps(['abcd'[r[7]] for r in lesson['grammar']])],
            explanation_vi=' '.join(r[9] for r in lesson['grammar'])))
        cards = [dict(item_id=targets[word], question_ja=question, cue_vi=cue, model_ja=model,
                      question_vi=q_vi, model_vi=m_vi)
                 for word, question, cue, model, q_vi, m_vi in lesson['speaking']]
        units.append((uid, dict(
            unit_id=uid, level='N4', sequence=index, title_vi=lesson['title_vi'],
            title_ja=lesson['title_ja'], objective_vi=lesson['objective_vi'],
            status='published_editorial', lesson_kind='thematic',
            prerequisite_unit_ids=[] if index == 1 else [f'n4-kaiwa-u{index-1:03}'],
            vocab_ids=vocab_ids, grammar_ids=grammar_ids, kanji_ids=[],
            integration_target_ids=grammar_ids, active_exercise_ids=ids,
            stage_order=['flashcards','vocab_test','grammar_lesson','grammar_test','integration'],
            speaking_practice=dict(objective_vi=lesson['objective_vi'], cards=cards),
            shadowing=dict(status='deferred', script=[], audio_path=None),
            supporting_notes_vi=[
                'Học nghĩa và cách đọc trên thẻ, rồi tự nói từ trước khi nghe mẫu.',
                'Sau phần ngữ pháp, mở Luyện nghe–đáp để dùng lại từ và mẫu câu.',
                'Ôn mục đến hạn, rồi tự thay người, đồ vật hoặc thời gian trong câu mẫu.',
            ],
            editorial_release_id=RELEASE, attribution='OpenJLPT corpus CC-BY-SA-4.0; examples and Vietnamese notes authored for this course',
            course_scope='introductory_N4_conversation_not_full_JLPT_coverage')))
    return units, items, exercises


def install(db, run_id=None, dry_run=False):
    units, items, exercises = build()
    run = db.get(CurriculumGenerationRun, run_id) if run_id else None
    if not dry_run and (not run or set(run.content.get('levels', [])) != {'N4','N3','N2'}
            or not run.content.get('training_report', {}).get('training_completed')):
        raise ValueError('Import the completed N4–N2 generation run before installing this release')
    prepared = [(CurriculumUnit, uid, content, {}) for uid, content in units]
    prepared += [(CurriculumItem, key, content, dict(unit_id=uid)) for key, uid, content in items]
    prepared += [(CurriculumExercise, key, content, dict(unit_id=uid, stage=stage))
                 for key, uid, stage, content in exercises]
    created = 0
    for cls, key, content, fields in prepared:
        if cls is CurriculumUnit:
            content = dict(content, source_training_run_id=run_id)
        old = db.get(cls, key)
        if old and (old.content != content or any(getattr(old, k) != v for k, v in fields.items())):
            raise ValueError('Existing release differs, use a new version: ' + key)
        if not old:
            created += 1
            if not dry_run:
                db.add(cls(id=key, content=content, **fields))
    if not dry_run:
        db.commit()
    return dict(release=RELEASE, units=len(units), vocabulary=36, grammar=12,
                exercises=len(exercises), speaking_turns=18, would_insert=created,
                dry_run=dry_run, source_training_run_id=run_id,
                lesson_provenance='assistant_authored_grounded_in_bundled_openjlpt')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--run-id')
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    with Session(engine) as db:
        print(json.dumps(install(db, args.run_id, args.dry_run), ensure_ascii=False))
