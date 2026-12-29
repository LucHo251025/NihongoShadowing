import json
import unittest
from api.scripts.build_n4_25_training import build, OUTPUT


class N425TrainingTests(unittest.TestCase):
    def test_split_source_coverage_and_answers(self):
        root = OUTPUT
        manifest = build(root)
        outline = json.loads((root/'unit_outline.json').read_text(encoding='utf-8'))
        self.assertEqual(len(outline), 25)
        source_groups = [source for unit in outline for source in unit['source_units']]
        self.assertEqual(len(source_groups),63)
        self.assertEqual(len(set(source_groups)),63)
        split_units, source_ids = [], []
        for split in ('train','validation','test'):
            rows = [json.loads(line) for line in (root/f'{split}.jsonl').read_text(encoding='utf-8').splitlines()]
            self.assertEqual(len(rows),manifest['counts'][split])
            split_units.append({row['unit_id'] for row in rows})
            source_ids.append({row['source_item_ids'][0] for row in rows})
            for row in rows:
                answer=json.loads(row['messages'][-1]['content'])
                options=answer['options']
                self.assertEqual(len({o['text'] for o in options}),4)
                self.assertEqual(len([o for o in options if o['id']==answer['answer_id']]),1)
                self.assertTrue(answer['review_required'])
        for sets in (split_units,source_ids):
            self.assertFalse(sets[0] & sets[1])
            self.assertFalse(sets[0] & sets[2])
            self.assertFalse(sets[1] & sets[2])
        self.assertFalse(manifest['training_completed'])

