"""Import verified training outputs as private drafts, never as published questions."""
import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile
from sqlalchemy.orm import Session
from ..database import Base, engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumGenerationRun

MANIFEST = Path(__file__).resolve().parents[1] / 'data/question_generation_manifest.json'


def question_payload(content):
    question = {k: content[k] for k in ['type', 'options', 'explanation_vi']}
    question.update(prompt_vi=content['prompt'], review_required=True)
    if content['type'] == 'multiple_choice_cloze':
        question.update(sentence_ja=content['sentence_ja'], answer_id=content['accepted_answers'][0])
    else:
        question.update(prefix=content['prefix'], suffix=content['suffix'], star_index=content['star_index'],
                        correct_order=json.loads(content['accepted_answers'][0]))
    return question


def apply_review(db, run_id, review_path):
    """Annotate private drafts only; this function cannot approve or publish them."""
    report = json.loads(Path(review_path).read_text(encoding='utf-8'))
    if report.get('release_decision') != 'not_ready_for_publication' or report.get('automatic_approval') is not False:
        raise ValueError('Only a non-publishing review report is supported')
    candidates = db.query(CurriculumExercise).filter_by(stage='generated_draft').all()
    by_key = {}
    for exercise in candidates:
        c = exercise.content
        if c.get('generation_run_id') == run_id:
            key = (exercise.unit_id, c['jlpt_item_type'], tuple(c['target_item_ids']))
            by_key.setdefault(key, []).append(exercise)
    prepared, seen = [], set()
    for finding in report['findings']:
        key = (finding['unit_id'], finding['jlpt_item_type'], tuple(finding['target_item_ids']))
        matches = by_key.get(key, [])
        if key in seen or len(matches) != 1:
            raise ValueError('Review does not identify exactly one draft in this run')
        seen.add(key)
        exercise = matches[0]
        c = exercise.content
        question = question_payload(c)
        digest = hashlib.sha256(json.dumps(question, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
        status = finding['review_status']
        note = finding.get('note_vi', finding.get('note_vi_ascii'))
        if (digest != finding['question_sha256'] or status not in
                {'rejected_language', 'rejected_pedagogical', 'needs_language_review'}
                or not isinstance(note, str) or not note.strip()):
            raise ValueError('Review content or status does not match the generated draft')
        updated = dict(c, review_status=status,
                       language_review={'source': report['review_source'], 'note_vi': note,
                                        'question_sha256': digest})
        if updated != c:
            prepared.append((exercise, updated))
    for exercise, updated in prepared:
        exercise.content = updated
    db.commit()
    return {'reviewed': len(report['findings']), 'updated': len(prepared), 'published': 0}


def load_manifest(path):
    path = Path(path)
    if path.suffix.lower() == '.zip':
        with ZipFile(path) as archive:
            return json.loads(archive.read('data/manifest.json'))
    return json.loads(path.read_text(encoding='utf-8'))


def import_result(db, result, expected_manifest=MANIFEST, *, dry_run=False):
    expected = load_manifest(expected_manifest)
    release_levels = expected.get('levels')
    levels = {'N5'} if release_levels is None else set(release_levels)
    if not levels or not levels <= {'N5', 'N4', 'N3', 'N2'}:
        raise ValueError('Unknown levels in training manifest')
    with ZipFile(result) as archive:
        def read(name, limit=10_000_000):
            if archive.getinfo(name).file_size > limit:
                raise ValueError('Training artifact exceeds size limit')
            return archive.read(name)
        folder = 'exports/n5-generated-run/' if release_levels is None else 'generation/'
        adapter = 'models/n5-question-generator/' if release_levels is None else 'adapter/'
        run = json.loads(read(folder + 'generation_run.json'))
        payload = read(folder + 'questions.jsonl')
        training = json.loads(read(adapter + 'training_report.json'))
        weights = read(adapter + 'adapter_model.safetensors', limit=300_000_000)
    fingerprint = expected['dataset_fingerprint']
    if (run.get('task') != 'generate_question' or run.get('dataset_fingerprint') != fingerprint
            or training.get('dataset_fingerprint') != fingerprint or run.get('training_report') != training):
        raise ValueError('Result does not match the question-generation dataset')
    if not training.get('training_completed') or training.get('smoke_test_only') or training.get('optimizer_steps', 0) <= 5:
        raise ValueError('Completed non-smoke training evidence required')
    if release_levels is not None and (
        run.get('levels') != release_levels or run.get('generation_completed') is not True
        or run.get('automatic_publication') is not False
    ):
        raise ValueError('A completed draft-only generation release for these levels is required')
    if hashlib.sha256(weights).hexdigest() != run.get('adapter_sha256') or hashlib.sha256(payload).hexdigest() != run.get('questions_sha256'):
        raise ValueError('Training artifact hash mismatch')
    rows = [json.loads(line) for line in payload.decode('utf-8').splitlines() if line]
    if not rows or len(rows) != run.get('accepted_structure_only'):
        raise ValueError('Empty or inconsistent generated question count')
    run_id = 'gen-' + hashlib.sha256(json.dumps(run, sort_keys=True).encode()).hexdigest()[:40]
    previous = db.get(CurriculumGenerationRun, run_id)
    if previous:
        if previous.content != run:
            raise ValueError('Conflicting generation run')
        return {'run_id': run_id, 'inserted': 0, 'already_imported': len(rows), 'status': 'pending_language_review'}
    prepared = []
    for row in rows:
        unit_id, question = row['unit_id'], row['question']
        unit = db.get(CurriculumUnit, unit_id)
        if not unit or unit.content['level'] not in levels or unit.content['status'].startswith('archived_'):
            raise ValueError('Unknown or archived target unit')
        if release_levels is not None and row.get('level') != unit.content['level']:
            raise ValueError('Question level does not match its unit')
        if release_levels is not None and (
            not row['target_item_ids'] or len(set(row['target_item_ids'])) != len(row['target_item_ids'])
        ):
            raise ValueError('Expected unique, nonempty learning targets')
        for key in row['target_item_ids']:
            item = db.get(CurriculumItem, key)
            if not item or item.unit_id != unit_id:
                raise ValueError('Generated question targets an item in another unit')
        options = question.get('options', [])
        if not isinstance(options, list) or len(options) != 4 or not all(isinstance(o, dict) for o in options):
            raise ValueError('Expected four options')
        ids, texts = [o.get('id') for o in options], [o.get('text') for o in options]
        if (not all(isinstance(k, str) for k in ids) or set(ids) != set('abcd') or
                not all(isinstance(t, str) and t.strip() for t in texts) or len(set(texts)) != 4):
            raise ValueError('Invalid option IDs or texts')
        if question.get('review_required') is not True or not all(isinstance(question.get(k), str) and question[k].strip() for k in ['prompt_vi', 'explanation_vi']):
            raise ValueError('Missing review status or explanation')
        content = {k: question[k] for k in ['type', 'options', 'explanation_vi']}
        content.update(unit_id=unit_id, target_item_ids=row['target_item_ids'], prompt=question['prompt_vi'],
                       jlpt_item_type=row['jlpt_item_type'], review_status='pending_language_review',
                       provenance='model_generation', generation_run_id=run_id, answer_visibility='server_only')
        if question['type'] == 'multiple_choice_cloze':
            if question.get('answer_id') not in ids or not isinstance(question.get('sentence_ja'), str) or not question['sentence_ja'].strip():
                raise ValueError('Invalid cloze answer')
            content.update(sentence_ja=question['sentence_ja'], accepted_answers=[question['answer_id']])
        elif question['type'] == 'star_order':
            order = question.get('correct_order')
            if (not isinstance(order, list) or len(order) != 4 or not all(isinstance(k, str) for k in order)
                    or set(order) != set(ids) or type(question.get('star_index')) is not int or question['star_index'] not in range(4)):
                raise ValueError('Invalid star order')
            if not all(isinstance(question.get(k), str) for k in ['prefix', 'suffix']):
                raise ValueError('Invalid sentence boundaries')
            content.update(prefix=question['prefix'], suffix=question['suffix'], star_index=question['star_index'],
                           accepted_answers=[json.dumps(order)])
        else:
            raise ValueError('Unsupported generated question type')
        key = 'generated:' + hashlib.sha256(json.dumps(content, sort_keys=True, ensure_ascii=False).encode()).hexdigest()[:48]
        content['exercise_id'] = key
        prepared.append(CurriculumExercise(id=key, unit_id=unit_id, stage='generated_draft', content=content))
    if len({row.id for row in prepared}) != len(prepared):
        raise ValueError('Duplicate generated questions')
    if dry_run:
        return {'run_id': run_id, 'would_insert': len(prepared), 'inserted': 0,
                'status': 'pending_language_review'}
    db.add(CurriculumGenerationRun(id=run_id, content=run))
    db.add_all(prepared)
    db.commit()
    return {'run_id': run_id, 'inserted': len(prepared), 'already_imported': 0, 'status': 'pending_language_review'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--result', type=Path, required=True)
    parser.add_argument('--review', type=Path)
    parser.add_argument('--manifest', type=Path, default=MANIFEST)
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    if args.dry_run and args.review:
        parser.error('--review cannot be used with --dry-run')
    if not args.dry_run:
        Base.metadata.create_all(engine)
    with Session(engine) as db:
        result = import_result(db, args.result, args.manifest, dry_run=args.dry_run)
        if args.review:
            result['language_review'] = apply_review(db, result['run_id'], args.review)
        print(json.dumps(result, ensure_ascii=False))
