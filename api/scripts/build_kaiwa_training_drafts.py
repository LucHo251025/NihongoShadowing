"""Build level-separated, review-required SFT samples; never publish lessons."""
import csv
import hashlib
import json
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

DATA = Path(__file__).resolve().parents[1] / 'data'
OUTPUT = DATA / 'kaiwa_training_drafts'
LEVELS = ('N4', 'N3', 'N2')
SYSTEM = ('Bạn là người biên soạn bài luyện tiếng Nhật. Hãy dùng cấp độ và mục tiêu được cung cấp, '
          'giải thích bằng tiếng Việt, trả về JSON và đánh dấu review_required=true. '
          'Không tự nhận là đề JLPT chính thức. Chỉ sử dụng nội dung phù hợp cấp độ; '
          'bài luyện cần được giáo viên rà soát trước khi xuất bản.')
LEVEL_POLICY = {
    'N4': 'Dùng kiến thức N5 và N4; câu ngắn về sinh hoạt, dự định và nhờ giúp đỡ.',
    'N3': 'Dùng kiến thức đến N3; tăng dần ngữ cảnh, giải thích lý do và trao đổi công việc thường ngày.',
    'N2': 'Dùng kiến thức đến N2; luyện diễn đạt ý kiến, tình huống công việc và cách nói lịch sự phù hợp.',
}


def _message(level, unit_id, kind, request, answer, source_ids):
    request = dict(request, difficulty_policy={
        'level': level, 'guidance_vi': LEVEL_POLICY[level],
        'avoid_higher_level_content': True,
        'review_note_vi': 'Kiểm tra độ khó, ngữ pháp và đáp án trước khi sử dụng.',
    })
    return {
        'task': kind, 'level': level, 'unit_id': unit_id,
        'source_item_ids': source_ids,
        'quality': 'assistant_authored_requires_teacher_review',
        'messages': [
            {'role': 'system', 'content': SYSTEM},
            {'role': 'user', 'content': json.dumps(request, ensure_ascii=False)},
            {'role': 'assistant', 'content': json.dumps(answer, ensure_ascii=False)},
        ],
    }


def _question(level, unit, kind, target, sentence, choices, correct, explanation, source_id, translation='', topic=''):
    if len(choices) != 4 or len(set(choices)) != 4 or choices.count(correct) != 1:
        raise ValueError('Invalid choices for ' + unit)
    # Rotate positions deterministically; do not teach the model a fixed answer letter.
    shift = int(hashlib.sha256((unit + kind + target).encode()).hexdigest()[:2], 16) % 4
    ordered = choices[shift:] + choices[:shift]
    request = {'task': 'generate_question', 'level': level, 'unit_id': unit,
               'jlpt_item_type': kind, 'target': target, 'topic_vi': topic,
               'instruction_vi': 'Tạo một câu ngắn đúng cấp độ, có bốn lựa chọn, một đáp án và lời giải tiếng Việt.'}
    answer = {'type': 'multiple_choice_cloze',
              'prompt_vi': 'Chọn từ thích hợp.' if kind == 'contextual_vocabulary' else 'Chọn mẫu ngữ pháp thích hợp.',
              'sentence_ja': sentence, 'translation_vi': translation,
              'options': [{'id': key, 'text': value} for key, value in zip('abcd', ordered)],
              'answer_id': 'abcd'[ordered.index(correct)], 'explanation_vi': explanation,
              'review_required': True}
    return _message(level, unit, 'generate_question', request, answer, [source_id])


def _kaiwa(level, unit, word, question, cue, reply, translation, source_id, topic=''):
    request = {'task': 'guided_kaiwa', 'level': level, 'unit_id': unit,
               'target': word, 'topic_vi': topic, 'question_ja': question, 'cue_vi': cue,
               'instruction_vi': 'Tạo một câu trả lời mẫu tự nhiên và bản dịch tiếng Việt.'}
    answer = {'model_ja': reply, 'model_vi': translation, 'review_required': True}
    return _message(level, unit, 'guided_kaiwa', request, answer, [source_id])


def build(output=OUTPUT):
    with ZipFile(DATA / 'curriculum_dataset.zip') as archive:
        items = [json.loads(line) for line in archive.read('items.jsonl').splitlines()]
    words, grammar = {}, {}
    for item in items:
        level, source = item['level'], item['source']
        if item['kind'] == 'vocab':
            for word in [source['word'], *source.get('other_forms', [])]:
                words.setdefault((level, word), item['item_id'])
        elif item['kind'] == 'grammar':
            grammar[(level, source['id'])] = item

    lessons = []
    n4 = json.loads((DATA / 'n4_kaiwa_lessons.json').read_text(encoding='utf-8'))
    for index, lesson in enumerate(n4['lessons'], 1):
        unit = f'n4-kaiwa-u{index:03}'
        rows = []
        for word, meaning, example, translation, tip in lesson['words']:
            source_id = words[('N4', word)]
            alternatives = [row[0] for row in lesson['words'] if row[0] != word][:3]
            if example.count(word) != 1:
                # Conjugated targets need manual editing before a cloze can be made.
                continue
            rows.append(_question('N4', unit, 'contextual_vocabulary', word,
                example.replace(word, '（　）', 1), [word, *alternatives], word,
                f'Điền 「{word}」, nghĩa là “{meaning}”. {tip}', source_id, translation, lesson['title_vi']))
        for slug, meaning, formation, example, translation, sentence, choices, correct, prompt, tip in lesson['grammar']:
            grammar_item = grammar[('N4', slug)]
            rows.append(_question('N4', unit, 'sentential_grammar', grammar_item['source']['pattern'], sentence,
                                  choices, choices[correct], tip, grammar_item['item_id'], translation, lesson['title_vi']))
        for word, question, cue, reply, question_vi, reply_vi in lesson['speaking']:
            rows.append(_kaiwa('N4', unit, word, question, cue, reply, reply_vi, words[('N4', word)], lesson['title_vi']))
        lessons.append(('N4', unit, rows))

    seed = json.loads((DATA / 'n3_n2_kaiwa_training_seeds.json').read_text(encoding='utf-8'))
    counters = Counter()
    for lesson in seed['lessons']:
        level = lesson['level']
        counters[level] += 1
        unit = f'{level.lower()}-kaiwa-draft-u{counters[level]:03}'
        word, slug = lesson['word'], lesson['grammar_id']
        word_id, grammar_item = words[(level, word)], grammar[(level, slug)]
        rows = [
            _question(level, unit, 'contextual_vocabulary', word, lesson['vocab_sentence'],
                      lesson['vocab_options'], lesson['vocab_answer'],
                      f'Điền 「{word}」. {lesson["vocab_translation"]}', word_id, lesson['vocab_translation'], lesson['topic']),
            _question(level, unit, 'sentential_grammar', grammar_item['source']['pattern'], lesson['grammar_sentence'],
                      lesson['grammar_options'], lesson['grammar_answer'], lesson['grammar_explanation'], grammar_item['item_id'],
                      lesson['grammar_translation_vi'], lesson['topic']),
            _kaiwa(level, unit, word, lesson['question'], lesson['cue'], lesson['reply'], lesson['reply_vi'], word_id, lesson['topic']),
        ]
        lessons.append((level, unit, rows))

    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    splits = {'train': [], 'validation': [], 'test': []}
    for level in LEVELS:
        units = sorted((x for x in lessons if x[0] == level),
                       key=lambda x: hashlib.sha256(x[1].encode()).hexdigest())
        if len(units) < 3:
            raise ValueError('At least three units required per level')
        for index, (_, _, rows) in enumerate(units):
            split = 'test' if index == 0 else 'validation' if index == 1 else 'train'
            splits[split].extend(rows)
    for split, rows in splits.items():
        (output / f'{split}.jsonl').write_text(
            ''.join(json.dumps(row, ensure_ascii=False) + '\n' for row in rows), encoding='utf-8')
    with (output / 'review_worklist.csv').open('w', encoding='utf-8-sig', newline='') as file:
        writer = csv.DictWriter(file, fieldnames=['level', 'unit_id', 'split', 'task', 'target',
            'prompt_ja', 'translation_vi', 'choices', 'answer', 'explanation_vi',
            'source_item_ids', 'review_status', 'review_notes'])
        writer.writeheader()
        for split, rows in splits.items():
            for row in rows:
                request, answer = [json.loads(message['content']) for message in row['messages'][1:]]
                writer.writerow({'level': row['level'], 'unit_id': row['unit_id'], 'split': split,
                    'task': row['task'], 'target': request['target'],
                    'prompt_ja': answer.get('sentence_ja', request.get('question_ja', '')),
                    'translation_vi': answer.get('translation_vi', answer.get('model_vi', '')),
                    'choices': ' | '.join(f"{o['id']}: {o['text']}" for o in answer.get('options', [])),
                    'answer': answer.get('answer_id', answer.get('model_ja', '')),
                    'explanation_vi': answer.get('explanation_vi', ''),
                    'source_item_ids': ', '.join(row['source_item_ids']),
                    'review_status': 'pending', 'review_notes': ''})
    digest = hashlib.sha256()
    for name in ('train', 'validation', 'test'):
        digest.update(name.encode())
        digest.update((output / f'{name}.jsonl').read_bytes())
    manifest = {'version': 'kaiwa-n4-n3-n2-drafts-v1', 'levels': list(LEVELS),
                'quality': 'assistant_authored_requires_teacher_review', 'automatic_publication': False,
                'training_completed': False, 'official_exam': False,
                'split_by': 'unit_id_within_level', 'dataset_fingerprint': digest.hexdigest(),
                'counts': {name: len(rows) for name, rows in splits.items()},
                'by_level': {level: {name: sum(row['level'] == level for row in rows)
                                     for name, rows in splits.items()} for level in LEVELS},
                'source': 'OpenJLPT CC-BY-SA-4.0; authored examples and Vietnamese notes',
                'scope': 'Starter samples, not a full JLPT curriculum; do not combine with other splits without deduplicating source targets.'}
    (output / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return manifest


if __name__ == '__main__':
    print(json.dumps(build(), ensure_ascii=True, indent=2))
