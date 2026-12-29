"""Create private upload-ready per-level SFT inputs; never start a training run."""
import argparse
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

from .combine_kaiwa_training_drafts import DEFAULT_OUTPUT, LEVELS, SPLITS, _fingerprint, _load

WORKSPACE = Path(__file__).resolve().parents[3]
TRAINING_ROOT = WORKSPACE / 'dataTraining'
DEFAULT_PACKAGE = TRAINING_ROOT / 'exports/kaiwa-n4-n3-n2-combined-v1.zip'
DEFAULT_LEVEL_DIR = TRAINING_ROOT / 'data/learning/kaiwa_n4_n3_n2_levels_v1'


def package(source=DEFAULT_OUTPUT, level_dir=DEFAULT_LEVEL_DIR, destination=DEFAULT_PACKAGE):
    source, level_dir, destination = (Path(p).resolve() for p in (source, level_dir, destination))
    if level_dir == source or source in level_dir.parents:
        raise ValueError('Level outputs must not overwrite the combined input')
    source_manifest = json.loads((source / 'manifest.json').read_text(encoding='utf-8'))
    if _fingerprint(source) != source_manifest['dataset_fingerprint']:
        raise ValueError('Combined dataset fingerprint mismatch')
    rows = _load(source)
    manifests = {}
    for level in LEVELS:
        folder = level_dir / level
        folder.mkdir(parents=True, exist_ok=True)
        counts = {}
        for split in SPLITS:
            selected = [row for row in rows[split] if row['level'] == level]
            if not selected:
                raise ValueError(f'Missing {level} {split} data')
            counts[split] = len(selected)
            (folder / f'{split}.jsonl').write_text(
                ''.join(json.dumps(row, ensure_ascii=False) + '\n' for row in selected), encoding='utf-8')
        manifest = {'level': level, 'counts': counts, 'dataset_fingerprint': _fingerprint(folder),
                    'parent_fingerprint': source_manifest['dataset_fingerprint'],
                    'training_completed': False, 'automatic_publication': False,
                    'quality': 'unreviewed_bootstrap_and_assistant_authored_drafts'}
        (folder / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        manifests[level] = manifest
    destination.parent.mkdir(parents=True, exist_ok=True)
    readme = ('N4, N3, N2 SFT inputs and the existing QLoRA trainer.\n'
              'Train N4 first, then N3, then N2, each with its own output directory.\n'
              'These fingerprints differ from checkpoint-110: do not resume that optimizer.\n'
              'Outputs are unreviewed drafts; no model or publication is included.\n')
    with ZipFile(destination, 'w', ZIP_DEFLATED) as archive:
        archive.writestr('README.txt', readme)
        for name in ('__init__.py', 'train.py', 'build_question_generation.py', 'requirements-colab.txt'):
            archive.write(TRAINING_ROOT / 'learning' / name, f'learning/{name}')
        for name in ('NOTICE.md', 'LICENSE'):
            archive.write(TRAINING_ROOT / name, name)
        for level in LEVELS:
            for name in ('train.jsonl', 'validation.jsonl', 'test.jsonl', 'manifest.json'):
                archive.write(level_dir / level / name, f'data/{level}/{name}')
    return {'package': str(destination), 'levels': manifests, 'training_completed': False}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument('--level-dir', type=Path, default=DEFAULT_LEVEL_DIR)
    parser.add_argument('--package', type=Path, default=DEFAULT_PACKAGE)
    args = parser.parse_args()
    print(json.dumps(package(args.source, args.level_dir, args.package), ensure_ascii=True, indent=2))
