"""Create a 25-unit, review-required N4 reading training draft from the bundled corpus.

This prepares supervised reading examples, not completed lessons or a trained model.
The held-out units are disjoint. Original corpus IDs and licence are retained.
"""
from collections import Counter
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

DATA = Path(__file__).resolve().parents[1] / 'data'
OUTPUT = DATA / 'n4_25_training_drafts'
SYSTEM = ('Tạo câu hỏi luyện đọc tiếng Nhật trình độ N4 theo dữ liệu được cung cấp. '
          'Chỉ trả về JSON; câu hỏi cần được kiểm tra trước khi xuất bản.')


def build(output=OUTPUT):
    with ZipFile(DATA / 'curriculum_dataset.zip') as z:
        def rows(name):
            return [json.loads(line) for line in z.read(name).decode('utf-8').splitlines() if line.strip()]
        units = sorted((u for u in rows('units.jsonl') if u['level'] == 'N4'), key=lambda u: u['unit_id'])
        items = {i['item_id']: i for i in rows('items.jsonl') if i['level'] == 'N4'}
    if len(units) != 63:
        raise ValueError('Expected 63 original N4 source groups')
    vocab = [v for v in items.values() if v['kind'] == 'vocab' and v['source'].get('word') and v['source'].get('reading')]
    readings = sorted(set(v['source']['reading'] for v in vocab))
    if len(readings) < 4:
        raise ValueError('Not enough distinct reading choices')
    splits = {'train': [], 'validation': [], 'test': []}
    outline = []
    for n in range(25):
        sources = units[n * len(units) // 25:(n + 1) * len(units) // 25]
        uid = f'n4-25-u{n+1:03}'
        split = 'test' if n in (4, 14, 24) else 'validation' if n in (3, 13, 23) else 'train'
        vocab_ids = [v for u in sources for v in u.get('vocab_ids', [])]
        grammar_ids = [g for u in sources for g in u.get('grammar_ids', [])]
        outline.append({'unit_id': uid, 'source_units': [u['unit_id'] for u in sources],
                        'source_topics_vi': [u['title_vi'] for u in sources],
                        'vocab_ids': vocab_ids, 'grammar_ids': grammar_ids,
                        'split': split, 'status': 'planning_requires_editorial_review'})
        for key in vocab_ids:
            item = items.get(key)
            if not item or item['kind'] != 'vocab':
                raise ValueError('Invalid vocabulary ownership')
            src = item['source']
            word, correct = src.get('word'), src.get('reading')
            if not word or not correct:
                continue
            other = sorted((r for r in readings if r != correct),
                           key=lambda r: hashlib.sha256((key+'|'+r).encode()).digest())[:3]
            choices = [correct, *other]
            shift = int(hashlib.sha256(key.encode()).hexdigest()[:2], 16) % 4
            choices = choices[shift:] + choices[:shift]
            request = {'task': 'kanji_reading', 'level': 'N4', 'unit_id': uid,
                       'word': word, 'instruction_vi': 'Chọn cách đọc kana của từ.'}
            answer = {'type': 'multiple_choice_cloze', 'sentence_ja': word,
                      'options': [{'id': c, 'text': v} for c, v in zip('abcd', choices)],
                      'answer_id': 'abcd'[choices.index(correct)],
                      'explanation_vi': f'{word} đọc là {correct}.', 'review_required': True}
            splits[split].append({'task': 'kanji_reading', 'level': 'N4', 'unit_id': uid,
                                  'source_item_ids': [key], 'source_license': item.get('license'),
                                  'quality': 'source_derived_requires_teacher_review', 'messages': [
                                      {'role':'system','content':SYSTEM},
                                      {'role':'user','content':json.dumps(request,ensure_ascii=False)},
                                      {'role':'assistant','content':json.dumps(answer,ensure_ascii=False)}]})
    output = Path(output)
    output.mkdir(parents=True,exist_ok=True)
    (output/'unit_outline.json').write_text(json.dumps(outline,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    digest = hashlib.sha256()
    for split, rows_ in splits.items():
        payload = ''.join(json.dumps(row,ensure_ascii=False)+'\n' for row in rows_).encode('utf-8')
        (output/f'{split}.jsonl').write_bytes(payload)
        digest.update(split.encode()); digest.update(payload)
    manifest = {'version':'n4-25-reading-draft-v1','level':'N4','unit_count':25,
                'source_group_count':63,'task':'kanji_reading',
                'counts':{k:len(v) for k,v in splits.items()},'split_by':'unit_id',
                'source':'Bundled OpenJLPT corpus, CC-BY-SA-4.0',
                'dataset_fingerprint':digest.hexdigest(), 'training_completed':False,
                'automatic_publication':False,'quality':'source_derived_requires_teacher_review',
                'limitations':'Reading samples and 25-unit source outline only; grammar, Vietnamese explanations, kaiwa and completed lessons are not included.'}
    (output/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return manifest


if __name__ == '__main__':
    print(json.dumps(build(),ensure_ascii=True))
