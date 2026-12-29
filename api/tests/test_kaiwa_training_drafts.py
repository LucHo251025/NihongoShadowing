import csv
import json
import tempfile
import unittest
from collections import defaultdict
from pathlib import Path

from api.scripts.build_kaiwa_training_drafts import build


class KaiwaTrainingDraftTests(unittest.TestCase):
    def test_splits_are_valid_reproducible_and_remain_private_drafts(self):
        with tempfile.TemporaryDirectory() as first, tempfile.TemporaryDirectory() as second:
            report = build(first)
            self.assertEqual(report, build(second))
            self.assertFalse(report['training_completed'])
            self.assertFalse(report['automatic_publication'])
            unit_splits, source_splits = defaultdict(set), defaultdict(set)
            for split in ('train', 'validation', 'test'):
                paths = [Path(root) / f'{split}.jsonl' for root in (first, second)]
                self.assertEqual(paths[0].read_bytes(), paths[1].read_bytes())
                rows = [json.loads(line) for line in paths[0].read_text(encoding='utf-8').splitlines()]
                self.assertEqual(len(rows), report['counts'][split])
                self.assertEqual({row['level'] for row in rows}, {'N4', 'N3', 'N2'})
                for row in rows:
                    self.assertEqual(row['quality'], 'assistant_authored_requires_teacher_review')
                    unit_splits[(row['level'], row['unit_id'])].add(split)
                    for item_id in row['source_item_ids']:
                        source_splits[item_id].add(split)
                    request, answer = [json.loads(message['content']) for message in row['messages'][1:]]
                    self.assertEqual(request['level'], row['level'])
                    self.assertTrue(request['topic_vi'])
                    self.assertEqual(request['difficulty_policy']['level'], row['level'])
                    self.assertTrue(request['difficulty_policy']['avoid_higher_level_content'])
                    self.assertTrue(answer['review_required'])
                    if row['task'] == 'generate_question':
                        options = answer['options']
                        self.assertEqual({option['id'] for option in options}, set('abcd'))
                        self.assertEqual(len({option['text'] for option in options}), 4)
                        self.assertIn(answer['answer_id'], 'abcd')
                        self.assertEqual(answer['sentence_ja'].count('（　）'), 1)
                    else:
                        self.assertEqual(row['task'], 'guided_kaiwa')
                        self.assertTrue(answer['model_ja'] and answer['model_vi'])
            self.assertTrue(all(len(parts) == 1 for parts in unit_splits.values()))
            self.assertTrue(all(len(parts) == 1 for parts in source_splits.values()))
            with (Path(first) / 'review_worklist.csv').open(encoding='utf-8-sig', newline='') as file:
                review_rows = list(csv.DictReader(file))
            self.assertEqual(len(review_rows), sum(report['counts'].values()))
            self.assertTrue(all(row['review_status'] == 'pending' for row in review_rows))


if __name__ == '__main__':
    unittest.main()
