import json
import unittest
from api.scripts.build_n4_25_grammar_kaiwa import build, OUT


class GrammarKaiwaTests(unittest.TestCase):
    def test_all_units_have_both_tasks_and_disjoint_splits(self):
        manifest = build()
        self.assertEqual(manifest['unit_count'],25)
        rows=[]
        split_units={}
        for split in ('train','validation','test'):
            data=[json.loads(line) for line in (OUT/f'{split}.jsonl').read_text(encoding='utf-8').splitlines()]
            self.assertEqual(len(data),manifest['counts'][split])
            split_units[split]={r['unit_id'] for r in data}
            rows.extend(data)
            for row in data:
                answer=json.loads(row['messages'][-1]['content'])
                self.assertTrue(answer['review_required'])
                if row['task']=='sentential_grammar':
                    self.assertEqual(len(answer['options']),4)
                    self.assertIn(answer['answer_id'],{o['id'] for o in answer['options']})
        self.assertFalse(split_units['train'] & split_units['test'])
        self.assertFalse(split_units['train'] & split_units['validation'])
        self.assertFalse(split_units['test'] & split_units['validation'])
        for uid in set.union(*split_units.values()):
            self.assertEqual({r['task'] for r in rows if r['unit_id']==uid},{'sentential_grammar','guided_kaiwa'})
            self.assertEqual(len([r for r in rows if r['unit_id']==uid]),4)
        self.assertEqual(len(rows),100)
        self.assertFalse(manifest['training_completed'])
