"""Combine the existing N4–N2 training corpus and supplemental kaiwa drafts safely.

Never change the original split or overwrite either input. A supplemental unit
whose source targets belong to different existing splits is omitted entirely.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path

SPLITS = ('train', 'validation', 'test')
LEVELS = ('N4', 'N3', 'N2')
DATA = Path(__file__).resolve().parents[1] / 'data'
WORKSPACE = Path(__file__).resolve().parents[3]
DEFAULT_BASE = WORKSPACE / 'dataTraining/data/learning/question_generation_n4_n3_n2'
DEFAULT_SUPPLEMENT = DATA / 'kaiwa_training_drafts'
DEFAULT_OUTPUT = WORKSPACE / 'dataTraining/data/learning/kaiwa_n4_n3_n2_combined_v1'


def _load(directory):
    return {split: [json.loads(line) for line in (directory / f'{split}.jsonl').read_text(encoding='utf-8').splitlines() if line.strip()]
            for split in SPLITS}


def _fingerprint(directory):
    digest = hashlib.sha256()
    for name in SPLITS:
        digest.update(name.encode())
        digest.update((directory / f'{name}.jsonl').read_bytes())
    return digest.hexdigest()


def build(base=DEFAULT_BASE, supplement=DEFAULT_SUPPLEMENT, output=DEFAULT_OUTPUT):
    base, supplement, output = (Path(path).resolve() for path in (base, supplement, output))
    if output in (base, supplement) or base in output.parents or supplement in output.parents:
        raise ValueError('Output must not overwrite or be inside an input dataset')
    original, additional = _load(base), _load(supplement)
    base_manifest = json.loads((base / 'manifest.json').read_text(encoding='utf-8'))
    extra_manifest = json.loads((supplement / 'manifest.json').read_text(encoding='utf-8'))
    if base_manifest['dataset_fingerprint'] != _fingerprint(base) or extra_manifest['dataset_fingerprint'] != _fingerprint(supplement):
        raise ValueError('Input dataset fingerprint mismatch')
    source_splits, unit_splits = defaultdict(set), defaultdict(set)
    for split, rows in original.items():
        for row in rows:
            if row['level'] not in LEVELS:
                raise ValueError('Unexpected level in base dataset')
            source_splits[row['source_item_id']].add(split)
            unit_splits[(row['level'], row['unit_id'])].add(split)
    if any(len(parts) > 1 for parts in list(source_splits.values()) + list(unit_splits.values())):
        raise ValueError('Base dataset already leaks targets or units across splits')
    groups = defaultdict(list)
    for rows in additional.values():
        for row in rows:
            if row['level'] not in LEVELS or row.get('quality') != 'assistant_authored_requires_teacher_review':
                raise ValueError('Unexpected supplemental row')
            groups[(row['level'], row['unit_id'])].append(row)
    combined = {key: list(value) for key, value in original.items()}
    skipped, included = [], Counter()
    for (level, unit), rows in sorted(groups.items()):
        source_ids = {source for row in rows for source in row['source_item_ids']}
        required = set().union(*(source_splits[source] for source in source_ids), unit_splits[(level, unit)])
        if len(required) > 1:
            skipped.append({'level': level, 'unit_id': unit, 'reason': 'source_targets_in_multiple_base_splits'})
            continue
        split = next(iter(required), 'train')
        combined[split].extend(rows)
        included[level] += len(rows)
        for source in source_ids:
            source_splits[source].add(split)
        unit_splits[(level, unit)].add(split)
    output.mkdir(parents=True, exist_ok=True)
    for split, rows in combined.items():
        (output / f'{split}.jsonl').write_text(
            ''.join(json.dumps(row, ensure_ascii=False) + '\n' for row in rows), encoding='utf-8')
    manifest = {
        'version': 'kaiwa-n4-n3-n2-combined-v1', 'levels': list(LEVELS),
        'dataset_fingerprint': _fingerprint(output),
        'base_fingerprint': base_manifest['dataset_fingerprint'],
        'supplement_fingerprint': extra_manifest['dataset_fingerprint'],
        'counts': {split: len(rows) for split, rows in combined.items()},
        'by_level': {level: {split: sum(row['level'] == level for row in rows)
                             for split, rows in combined.items()} for level in LEVELS},
        'supplemental_rows_included': dict(included), 'supplemental_units_skipped': skipped,
        'training_completed': False, 'automatic_publication': False,
        'quality': 'unreviewed_bootstrap_and_assistant_authored_drafts',
        'official_exam': False, 'split_by': 'original_unit_and_source_item',
        'note': 'New data fingerprint: do not resume an optimizer checkpoint from the original dataset.'}
    (output / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base', type=Path, default=DEFAULT_BASE)
    parser.add_argument('--supplement', type=Path, default=DEFAULT_SUPPLEMENT)
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    print(json.dumps(build(args.base, args.supplement, args.output), ensure_ascii=True, indent=2))
