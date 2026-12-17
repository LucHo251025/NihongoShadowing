"""Add short N5 practice examples to the existing unit-separated training set."""

import hashlib
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

from .simplify_n5_vocabulary import DATA, plan


TRAINING = Path(__file__).resolve().parents[3] / 'dataTraining'
SPLITS = ('train', 'validation', 'test')
BASE = 'data/learning/question_generation_n5_beginner_v2'


def export(training=TRAINING):
    exports = training / 'exports'
    build_path = exports / 'n5-beginner-v3-training.zip'
    glossary = json.loads((DATA / 'n5_vocabulary_vi.json').read_text(encoding='utf-8'))['items']
    difficulty = json.loads((DATA / 'n5_beginner_learning_policy.json').read_text(encoding='utf-8'))
    with ZipFile(DATA / 'curriculum_dataset.zip') as corpus:
        units = [unit for unit in map(json.loads, corpus.read('units.jsonl').splitlines()) if unit['level'] == 'N5']
        unit_order = ['n5-u001', *(f'n5-25-u{i:03}' for i in range(2, 26))]
        units = sorted(units, key=lambda unit: unit_order.index(unit['unit_id']))
        bank = {}
        for question in map(json.loads, corpus.read('exercises.private.jsonl').splitlines()):
            if question.get('stage') == 'vocab_test' and question.get('level') == 'N5':
                bank.setdefault(question['unit_id'], []).append(question)
    simplified = list(plan(units, bank, glossary, difficulty))
    removed = {question['source_exercise_id'] for question in simplified}
    rows = {}
    assignments = {}
    with ZipFile(exports / 'n5-beginner-v2-training.zip') as original:
        for split in SPLITS:
            examples = list(map(json.loads, original.read(f'{BASE}/{split}.jsonl').splitlines()))
            rows[split] = [row for row in examples if row['source_exercise_id'] not in removed]
            for row in examples:
                previous = assignments.setdefault(row['unit_id'], split)
                if previous != split:
                    raise ValueError('N5 unit crossed a benchmark split.')
        for question in simplified:
            unit_id = question['unit_id']
            item = glossary[question['target_item_ids'][0]]
            request = {
                'task': 'generate_question', 'level': 'N5', 'unit_id': unit_id,
                'jlpt_item_type': question['jlpt_item_type'], 'question_type': question['type'],
                'word': item['word'], 'reading': item['reading'], 'meaning_vi': item['meaning_vi'],
                'instruction_vi': 'Tạo câu nhận diện nghĩa bằng tiếng Việt, không dùng một câu Nhật khó làm ngữ cảnh.',
            }
            answer = {
                'type': question['type'], 'prompt_vi': question['prompt'], 'sentence_ja': question['sentence_ja'],
                'options': question['options'], 'answer_id': question['accepted_answers'][0],
                'explanation_vi': question['explanation_vi'], 'review_required': True,
            }
            rows[assignments[unit_id]].append({
                'task': 'generate_question', 'unit_id': unit_id, 'level': 'N5',
                'source_exercise_id': question['exercise_id'],
                'quality': 'dictionary_based_practice_requires_review',
                'messages': [
                    {'role': 'system', 'content': 'Biên soạn một câu luyện N5 cho người mới. Trả về JSON, đúng một đáp án và cần rà soát.'},
                    {'role': 'user', 'content': json.dumps(request, ensure_ascii=False)},
                    {'role': 'assistant', 'content': json.dumps(answer, ensure_ascii=False)},
                ],
            })
        fingerprint = hashlib.sha256()
        manifest = {'version': 'n5-beginner-v3', 'levels': ['N5'],
                    'training_completed': False, 'automatic_publication': False,
                    'split_by': 'unit_id', 'official_exam': False,
                    'simplified_vocabulary_examples': len(simplified),
                    'counts': {split: len(rows[split]) for split in SPLITS}}
        with ZipFile(build_path, 'w', ZIP_DEFLATED) as archive:
            for name in ('learning/train.py', 'learning/build_question_generation.py',
                         'learning/requirements-colab.txt', 'NOTICE.md', 'LICENSE'):
                archive.writestr(name, original.read(name))
            for split in SPLITS:
                content = ''.join(json.dumps(row, ensure_ascii=False) + '\n' for row in rows[split]).encode()
                fingerprint.update(split.encode())
                fingerprint.update(content)
                archive.writestr(f'data/{split}.jsonl', content)
            manifest['dataset_fingerprint'] = fingerprint.hexdigest()
            archive.writestr('data/manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest


if __name__ == '__main__':
    print(json.dumps(export(), ensure_ascii=False, indent=2))
