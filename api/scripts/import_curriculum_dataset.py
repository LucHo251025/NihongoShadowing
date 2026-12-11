"""Import the bundled curriculum without overwriting authored content or learner history."""
import json
from pathlib import Path
from zipfile import ZipFile

from sqlalchemy.orm import Session
from ..database import Base, engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise
from .seed_curriculum import seed

BUNDLE = Path(__file__).resolve().parents[1] / 'data/curriculum_dataset.zip'


def import_dataset(db, bundle=BUNDLE):
    with ZipFile(bundle) as archive:
        def rows(name):
            return [json.loads(line) for line in archive.read(name).decode('utf-8').splitlines() if line.strip()]
        units, items, exercises = rows('units.jsonl'), rows('items.jsonl'), rows('exercises.private.jsonl')
    ownership = {}
    for unit in units:
        for item_id in unit['vocab_ids'] + unit['grammar_ids'] + unit['kanji_ids']:
            if item_id in ownership:
                raise ValueError(f'Duplicate ownership: {item_id}')
            ownership[item_id] = unit['unit_id']
    if set(ownership) != {item['item_id'] for item in items}:
        raise ValueError('Dataset has missing or unassigned items')
    unit_ids = {unit['unit_id'] for unit in units}
    for exercise in exercises:
        if exercise['unit_id'] not in unit_ids or any(ownership.get(key) != exercise['unit_id'] for key in exercise['target_item_ids']):
            raise ValueError('Invalid exercise target')
    # The versioned authored seed owns Unit 1, including its attribution and history.
    seed(db)
    existing_units = {row.id: row for row in db.query(CurriculumUnit).all()}
    existing_items = {row.id: row for row in db.query(CurriculumItem).all()}
    existing_exercises = {row.id: row for row in db.query(CurriculumExercise).all()}
    def insert(cls, existing, key, content, **extra):
        if key in existing:
            row = existing[key]
            if row.content != content or any(getattr(row, field) != value for field, value in extra.items()):
                raise ValueError(f'Existing content differs; explicit migration required: {key}')
        else:
            db.add(cls(id=key, content=content, **extra))
    for unit in units:
        if unit['unit_id'] != 'n5-u001':
            insert(CurriculumUnit, existing_units, unit['unit_id'], unit)
    db.flush()
    for item in items:
        owner = ownership[item['item_id']]
        if owner != 'n5-u001':
            insert(CurriculumItem, existing_items, item['item_id'], item, unit_id=owner)
    for exercise in exercises:
        if exercise['unit_id'] != 'n5-u001':
            stage = exercise.get('stage') or ('vocab_test' if exercise['type'] == 'typed_reading' else 'grammar_test')
            insert(CurriculumExercise, existing_exercises, exercise['exercise_id'], exercise,
                   unit_id=exercise['unit_id'], stage=stage)
    db.commit()
    if sum(u['level'] == 'N5' for u in units) == 25:
        from .upgrade_n5_25 import upgrade
        upgrade(db, bundle)
    return {'units': len(units), 'items': len(items), 'active_exercises': len(exercises),
            'playable_units': sum(u['status'] != 'draft_auto_partition_not_publishable' for u in units),
            'draft_units': sum(u['status'] == 'draft_auto_partition_not_publishable' for u in units)}


if __name__ == '__main__':
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        print(json.dumps(import_dataset(db), ensure_ascii=False))
