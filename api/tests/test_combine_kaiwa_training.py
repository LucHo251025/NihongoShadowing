import json
import tempfile
import unittest
from pathlib import Path

from api.scripts.combine_kaiwa_training_drafts import SPLITS, _fingerprint, build


def write_dataset(path, rows):
    path.mkdir()
    for split in SPLITS:
        (path / f'{split}.jsonl').write_text(
            ''.join(json.dumps(row) + '\n' for row in rows.get(split, [])), encoding='utf-8')
    (path / 'manifest.json').write_text(json.dumps({'dataset_fingerprint': _fingerprint(path)}), encoding='utf-8')


class CombineKaiwaTrainingTests(unittest.TestCase):
    def test_preserves_base_splits_and_skips_conflicting_units(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            base, extra, out = root / 'base', root / 'extra', root / 'combined'
            write_dataset(base, {
                'train': [{'level': 'N3', 'unit_id': 'u1', 'source_item_id': 's1'}],
                'test': [{'level': 'N3', 'unit_id': 'u2', 'source_item_id': 's2'}],
            })
            def row(unit, source):
                return {'level': 'N3', 'unit_id': unit, 'source_item_ids': [source],
                        'quality': 'assistant_authored_requires_teacher_review'}
            write_dataset(extra, {'train': [row('keep', 's2'), row('skip', 's1'), row('skip', 's2')]})
            report = build(base, extra, out)
            self.assertEqual(report['counts'], {'train': 1, 'validation': 0, 'test': 2})
            self.assertEqual(report['supplemental_units_skipped'][0]['unit_id'], 'skip')
            test_rows = [json.loads(line) for line in (out / 'test.jsonl').read_text().splitlines()]
            self.assertEqual(test_rows[-1]['unit_id'], 'keep')
            self.assertFalse(report['training_completed'])
            self.assertFalse(report['automatic_publication'])
            self.assertEqual(report['dataset_fingerprint'], _fingerprint(out))
            with self.assertRaises(ValueError):
                build(base, extra, base)


if __name__ == '__main__':
    unittest.main()
