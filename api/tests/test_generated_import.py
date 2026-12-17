"""Test-only fabricated artifacts verify import rules; they are never real training evidence."""
import os
os.environ['DATABASE_BACKEND'] = 'sqlite'
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile
from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from api.database import Base
from api.models.curriculum import (CurriculumExercise, CurriculumGenerationRun, CurriculumItem,
                                   CurriculumProgress, CurriculumUnit)
from api.scripts.seed_curriculum import seed
from api.scripts.import_generated_questions import import_result, apply_review
from api.services.curriculum_service import exercises


class GeneratedImportTests(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine('sqlite://')
        Base.metadata.create_all(self.engine)
        self.tmp = tempfile.TemporaryDirectory()
        self.folder = Path(self.tmp.name)
        self.fingerprint = 'a' * 64
        self.manifest = self.folder / 'manifest.json'
        self.manifest.write_text(json.dumps({'dataset_fingerprint': self.fingerprint}))
        with Session(self.engine) as db:
            seed(db)

    def tearDown(self):
        self.engine.dispose()
        self.tmp.cleanup()

    def artifact(self, *, smoke=False, corrupt=False, level=None):
        weights = b'TEST FIXTURE ONLY - not trained model weights'
        training = {'training_completed': True, 'smoke_test_only': smoke, 'optimizer_steps': 177,
                    'dataset_fingerprint': self.fingerprint}
        question = {'unit_id': 'n5-u001', 'target_item_ids': [], 'jlpt_item_type': 'sentential_grammar',
                    'question': {'type': 'multiple_choice_cloze', 'prompt_vi': 'Chọn đáp án.',
                                 'sentence_ja': '田中さん（　）学生です。', 'answer_id': 'a',
                                 'explanation_vi': 'は nêu chủ đề.', 'review_required': True,
                                 'options': [{'id': k, 'text': v} for k, v in zip('abcd', ['は', 'を', 'で', 'と'])]}}
        if level:
            question.update(unit_id='n4-u001', level=level, target_item_ids=['grammar:example'])
        payload = (json.dumps(question, ensure_ascii=False) + '\n').encode()
        run = {'task': 'generate_question', 'dataset_fingerprint': self.fingerprint, 'training_report': training,
               'adapter_sha256': hashlib.sha256(weights).hexdigest(), 'questions_sha256': hashlib.sha256(payload).hexdigest(),
               'accepted_structure_only': 1}
        if level:
            run.update(levels=['N4', 'N3', 'N2'], generation_completed=True, automatic_publication=False)
        generation = 'generation' if level else 'exports/n5-generated-run'
        adapter = 'adapter' if level else 'models/n5-question-generator'
        target = self.folder / 'TEST-ONLY-result.zip'
        with ZipFile(target, 'w') as archive:
            archive.writestr(f'{generation}/generation_run.json', json.dumps(run))
            archive.writestr(f'{generation}/questions.jsonl', payload + (b'corrupt' if corrupt else b''))
            archive.writestr(f'{adapter}/training_report.json', json.dumps(training))
            archive.writestr(f'{adapter}/adapter_model.safetensors', weights)
        return target

    def test_import_is_idempotent_and_does_not_publish_or_change_progress(self):
        result = self.artifact()
        with Session(self.engine) as db:
            self.assertEqual(import_result(db, result, self.manifest)['inserted'], 1)
            self.assertEqual(import_result(db, result, self.manifest)['inserted'], 0)
            self.assertEqual(db.query(CurriculumGenerationRun).count(), 1)
            self.assertEqual(db.query(CurriculumExercise).filter_by(stage='generated_draft').count(), 1)
            self.assertEqual(len(exercises(db, 'n5-u001', 'vocab_test')), 6)
            self.assertEqual(db.query(CurriculumProgress).count(), 0)

    def test_smoke_run_and_tampered_outputs_cannot_be_imported(self):
        for settings in [{'smoke': True}, {'corrupt': True}]:
            with Session(self.engine) as db:
                with self.assertRaises(ValueError):
                    import_result(db, self.artifact(**settings), self.manifest)
                self.assertEqual(db.query(CurriculumGenerationRun).count(), 0)

    def test_advanced_release_validates_level_and_dry_run_keeps_drafts_private(self):
        bundle = self.folder / 'TEST-ONLY-dataset.zip'
        with ZipFile(bundle, 'w') as archive:
            archive.writestr('data/manifest.json', json.dumps({
                'dataset_fingerprint': self.fingerprint, 'levels': ['N4', 'N3', 'N2'],
            }))
        with Session(self.engine) as db:
            unit = CurriculumUnit(
                id='n4-u001',
                content={'level': 'N4', 'status': 'draft_auto_partition_not_publishable'},
            )
            db.add(unit)
            db.flush()
            db.add(CurriculumItem(id='grammar:example', unit_id=unit.id, content={'kind': 'grammar'}))
            db.commit()
            with self.assertRaisesRegex(ValueError, 'level does not match'):
                import_result(db, self.artifact(level='N3'), bundle)
            artifact = self.artifact(level='N4')
            self.assertEqual(import_result(db, artifact, bundle, dry_run=True)['would_insert'], 1)
            self.assertEqual(db.query(CurriculumGenerationRun).count(), 0)
            self.assertEqual(import_result(db, artifact, bundle)['inserted'], 1)
            self.assertEqual(db.query(CurriculumExercise).filter_by(stage='generated_draft').count(), 1)
            self.assertEqual(unit.content['status'], 'draft_auto_partition_not_publishable')
            self.assertEqual(db.query(CurriculumProgress).count(), 0)

    def test_review_is_bound_to_the_exact_question_and_never_publishes(self):
        artifact = self.artifact()
        with ZipFile(artifact) as archive:
            row = json.loads(archive.read('exports/n5-generated-run/questions.jsonl'))
        finding = {k: row[k] for k in ['unit_id', 'jlpt_item_type', 'target_item_ids']}
        finding.update(question_sha256='wrong', review_status='rejected_language', note_vi='Test review')
        report = {'release_decision': 'not_ready_for_publication', 'automatic_approval': False,
                  'review_source': 'test_fixture', 'findings': [finding]}
        path = self.folder / 'review.json'
        with Session(self.engine) as db:
            run = import_result(db, artifact, self.manifest)
            path.write_text(json.dumps(report))
            with self.assertRaises(ValueError):
                apply_review(db, run['run_id'], path)
            draft = db.query(CurriculumExercise).filter_by(stage='generated_draft').one()
            self.assertEqual(draft.content['review_status'], 'pending_language_review')
            finding['question_sha256'] = hashlib.sha256(json.dumps(row['question'], sort_keys=True, ensure_ascii=False).encode()).hexdigest()
            path.write_text(json.dumps(report))
            self.assertEqual(apply_review(db, run['run_id'], path)['updated'], 1)
            self.assertEqual(apply_review(db, run['run_id'], path)['updated'], 0)
            self.assertEqual(draft.stage, 'generated_draft')
            self.assertEqual(draft.content['review_status'], 'rejected_language')
            self.assertEqual(db.query(CurriculumProgress).count(), 0)


if __name__ == '__main__':
    unittest.main()
