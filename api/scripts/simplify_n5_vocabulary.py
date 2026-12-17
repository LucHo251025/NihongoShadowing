"""Replace difficult source cloze questions with short N5 meaning practice."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import unicodedata

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..database import engine
from ..models.curriculum import CurriculumExercise, CurriculumItem, CurriculumUnit


DATA = Path(__file__).resolve().parents[1] / 'data'
RELEASE = 'n5-vocab-recognition-v1'
KANJI = re.compile(r'[\u3400-\u4dbf\u4e00-\u9fff]')


def meaning_words(value):
    return set(re.findall(r'\w+', unicodedata.normalize('NFC', value).casefold()))


def beginner_question(question, profile, other_profiles):
    """Use the vocabulary unit's Vietnamese glossary instead of an unfamiliar sentence."""
    meaning = profile['meaning_vi']
    correct_words = meaning_words(meaning)
    choices = {meaning}
    used_words = set(correct_words)
    for candidate in other_profiles:
        label = candidate['meaning_vi']
        words = meaning_words(label)
        if not words or words & used_words:
            continue
        choices.add(label)
        used_words.update(words)
        if len(choices) == 4:
            break
    if len(choices) != 4:
        raise ValueError(f"Insufficient distinct meanings for {profile['item_id']}")
    ordered = sorted(
        choices,
        key=lambda label: hashlib.sha256(f"{question['exercise_id']}:{label}".encode()).digest(),
    )
    word, reading = profile['word'], profile['reading']
    content = {
        'unit_id': question['unit_id'],
        'stage': 'vocab_test',
        'target_item_ids': question['target_item_ids'],
        'type': 'multiple_choice_cloze',
        'prompt': 'Chọn nghĩa tiếng Việt của từ sau.',
        'sentence_ja': f'「{word}」',
        'options': [dict(id=key, text=label) for key, label in zip('abcd', ordered)],
        'accepted_answers': ['abcd'[ordered.index(meaning)]],
        'explanation_vi': f'「{word}」 đọc là {reading}, nghĩa là “{meaning}”.',
        'level': 'N5',
        'answer_visibility': 'server_only',
        'jlpt_item_type': 'vocabulary_meaning',
        'content_release': RELEASE,
        'source_exercise_id': question['exercise_id'],
        'review_status': 'dictionary_based_practice_requires_review',
        'official_exam': False,
    }
    encoded = json.dumps(content, sort_keys=True, ensure_ascii=False).encode()
    return dict(content, exercise_id='n5-vocab:' + hashlib.sha256(encoded).hexdigest())


def should_replace(question, sequence, allowed_kanji, max_chars):
    if (
        question.get('level') != 'N5'
        or question.get('jlpt_item_type') != 'contextual_vocabulary'
        or len(question.get('target_item_ids', [])) != 1
        or not question.get('source_example')
        or question.get('review_status') != 'generated_requires_teacher_review'
    ):
        return False
    sentence = question['sentence_ja']
    return (
        sequence <= 5
        or len(''.join(sentence.split())) > max_chars
        or bool(set(KANJI.findall(sentence)) - allowed_kanji)
    )


def plan(units, questions_by_unit, glossary, difficulty):
    allowed_kanji = set()
    for sequence, unit in enumerate(units, 1):
        profiles = [glossary[key] for key in unit['vocab_ids']]
        allowed_kanji.update(KANJI.findall(''.join(profile['word'] for profile in profiles)))
        allowed_kanji.update(key.removeprefix('kanji:') for key in unit['kanji_ids'])
        if sequence < 3:
            continue  # The first two units already have authored beginner releases.
        for question in questions_by_unit.get(unit['unit_id'], []):
            max_chars = difficulty[unit['unit_id']]['max_sentence_chars']
            if not should_replace(question, sequence, allowed_kanji, max_chars):
                continue
            profile = glossary[question['target_item_ids'][0]]
            yield beginner_question(question, profile, profiles)


def publish(db, *, dry_run=False, backup=None):
    glossary = json.loads((DATA / 'n5_vocabulary_vi.json').read_text(encoding='utf-8'))['items']
    difficulty = json.loads((DATA / 'n5_beginner_learning_policy.json').read_text(encoding='utf-8'))
    all_units = {row.id: row for row in db.scalars(select(CurriculumUnit)).all()}
    ids = ['n5-u001', *(f'n5-25-u{i:03}' for i in range(2, 26))]
    if any(key not in all_units or all_units[key].content.get('level') != 'N5' for key in ids):
        raise ValueError('Import the 25-unit N5 curriculum before applying this release.')
    bank = {key: [] for key in ids}
    for row in db.scalars(select(CurriculumExercise).where(CurriculumExercise.unit_id.in_(ids))):
        bank[row.unit_id].append(row)
    active = {
        key: all_units[key].content.get('active_exercise_ids', [
            row.id for row in bank[key] if row.stage in {'vocab_test', 'grammar_test', 'integration', 'grammar_review'}
        ]) for key in ids
    }
    candidates = {}
    for key, active_ids in active.items():
        selected = set(active_ids)
        candidates[key] = [
            row.content for row in bank[key] if row.stage == 'vocab_test' and row.id in selected
        ]
    prepared = list(plan([all_units[key].content for key in ids], candidates, glossary, difficulty))
    replacements = {}
    for question in prepared:
        replacements.setdefault(question['unit_id'], {})[question['source_exercise_id']] = question['exercise_id']
    count = Counter({key: len(value) for key, value in replacements.items()})
    if not dry_run:
        if backup is not None and replacements:
            with backup.open('x', encoding='utf-8') as stream:
                json.dump({key: all_units[key].content for key in replacements},
                          stream, ensure_ascii=False, indent=2)
        for question in prepared:
            existing = db.get(CurriculumExercise, question['exercise_id'])
            if existing is None:
                db.add(CurriculumExercise(
                    id=question['exercise_id'], unit_id=question['unit_id'],
                    stage=question['stage'], content=question,
                ))
            elif existing.content != question or existing.stage != question['stage']:
                raise ValueError(f"Conflicting question ID: {question['exercise_id']}")
        for key, aliases in replacements.items():
            unit = all_units[key]
            unit.content = {
                **unit.content,
                'active_exercise_ids': [aliases.get(qid, qid) for qid in active[key]],
                'exercise_replacements': {**unit.content.get('exercise_replacements', {}), **aliases},
            }
        db.commit()
    return {'release': RELEASE, 'dry_run': dry_run, 'units': len(count),
            'replaced': len(prepared), 'by_unit': dict(sorted(count.items()))}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true', help='Apply to the configured database')
    parser.add_argument('--backup', type=Path, help='Save original unit metadata before applying')
    args = parser.parse_args()
    with Session(engine) as session:
        print(json.dumps(publish(session, dry_run=not args.apply, backup=args.backup), ensure_ascii=False))
