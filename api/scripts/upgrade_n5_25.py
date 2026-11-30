"""Migrate the N5 scaffold to 25 units, preserving old attempts and Unit 1."""
import json
from datetime import datetime
from pathlib import Path
from zipfile import ZipFile
from sqlalchemy import select
from sqlalchemy.orm import Session
from ..database import Base, engine
from ..models.curriculum import (CurriculumUnit, CurriculumItem, CurriculumExercise,
                               CurriculumAttempt, CurriculumProgress, CurriculumReview)
from .import_curriculum_dataset import BUNDLE
from .seed_curriculum import seed


def upgrade(db, bundle=BUNDLE):
    with ZipFile(bundle) as archive:
        def read(name):
            return [json.loads(line) for line in archive.read(name).decode('utf-8').splitlines() if line]
        units, items, questions = read('units.jsonl'), read('items.jsonl'), read('exercises.private.jsonl')
        practice = read('jlpt_n5.private.jsonl')
    n5 = [u for u in units if u['level'] == 'N5']
    if len(n5) != 25 or len({u['unit_id'] for u in n5}) != 25:
        raise ValueError('Expected exactly 25 N5 units')
    owners = {}
    for unit in n5:
        for key in unit['vocab_ids'] + unit['grammar_ids'] + unit['kanji_ids']:
            if key in owners:
                raise ValueError('Repeated N5 item')
            owners[key] = unit['unit_id']
    expected = {i['item_id'] for i in items if i['level'] == 'N5'}
    if set(owners) != expected:
        raise ValueError('Incomplete N5 coverage')
    known_units = {u.id: u for u in db.query(CurriculumUnit).all()}
    current = {u['unit_id'] for u in n5}
    for unit in n5[1:]:
        old = known_units.get(unit['unit_id'])
        if old and old.content != unit:
            raise ValueError('Versioned N5 content differs; new revision required')
    seed(db)
    for row in known_units.values():
        if row.content['level'] == 'N5' and row.id not in current and row.id != 'intro-kana':
            row.content = {**row.content, 'status': 'archived_replaced_by_n5_25', 'replacement_curriculum': 'n5-25-v1'}
    for unit in n5[1:]:
        db.merge(CurriculumUnit(id=unit['unit_id'], content=unit))
    for unit in units:
        if unit['level'] == 'N4' and unit['prerequisite_unit_ids'] == [n5[-1]['unit_id']]:
            old = db.get(CurriculumUnit, unit['unit_id'])
            if old:
                old.content = {**old.content, 'prerequisite_unit_ids': unit['prerequisite_unit_ids']}
    db.flush()
    for item in items:
        owner = owners.get(item['item_id'])
        if owner and owner != 'n5-u001':
            db.merge(CurriculumItem(id=item['item_id'], unit_id=owner, content=item))
    for question in questions:
        if question['unit_id'] in current - {'n5-u001'}:
            if any(owners.get(key) != question['unit_id'] for key in question['target_item_ids']):
                raise ValueError('Foreign question target')
            old = db.get(CurriculumExercise, question['exercise_id'])
            if old and old.content != question:
                raise ValueError('Existing question differs; use a new revision ID')
            db.merge(CurriculumExercise(id=question['exercise_id'], unit_id=question['unit_id'], stage=question['stage'], content=question))
    for question in practice:
        content = {**question, 'exercise_id': question['exercise_id'] + ':jlpt', 'stage': 'jlpt_practice'}
        old = db.get(CurriculumExercise, content['exercise_id'])
        if old and old.content != content:
            raise ValueError('Existing practice question differs; use a new revision ID')
        db.merge(CurriculumExercise(id=content['exercise_id'], unit_id=content['unit_id'], stage='jlpt_practice', content=content))
    for review in db.query(CurriculumReview).all():
        if review.item_id in owners:
            review.unit_id = owners[review.item_id]
    db.commit()
    return {'n5_units': 25, 'vocabulary': sum(len(u['vocab_ids']) for u in n5),
            'grammar': sum(len(u['grammar_ids']) for u in n5), 'practice_questions': len(practice)}


if __name__ == '__main__':
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        tables = [CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumAttempt, CurriculumProgress, CurriculumReview]
        backup = Path('backups') / f'n5-before-25-{datetime.now():%Y%m%d-%H%M%S}.json'
        backup.parent.mkdir(exist_ok=True)
        backup.write_text(json.dumps({c.__tablename__: [dict(r) for r in db.execute(select(c.__table__)).mappings()]
                                      for c in tables}, ensure_ascii=False, default=str), encoding='utf-8')
        print('Backup:', backup)
        print(upgrade(db))
