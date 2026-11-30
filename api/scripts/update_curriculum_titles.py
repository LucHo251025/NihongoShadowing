"""Apply content-based draft titles without changing items, questions or progress."""
import json
from datetime import datetime
from pathlib import Path
from zipfile import ZipFile

from sqlalchemy.orm import Session
from database import engine
from models.curriculum import CurriculumUnit
from scripts.import_curriculum_dataset import BUNDLE


def update_titles(db, bundle=BUNDLE):
    with ZipFile(bundle) as archive:
        units = [json.loads(line) for line in archive.read('units.jsonl').decode('utf-8').splitlines()]
    edits = []
    for unit in units:
        if unit['status'] != 'draft_auto_partition_not_publishable':
            continue
        row = db.get(CurriculumUnit, unit['unit_id'])
        if row is None:
            raise ValueError('Import the dataset before updating titles')
        fields = {'title_vi', 'title_origin'}
        if {k: v for k, v in row.content.items() if k not in fields} != {k: v for k, v in unit.items() if k not in fields}:
            raise ValueError(f"Content differs; title migration refused: {row.id}")
        if row.content != unit:
            edits.append((row, unit))
    for row, unit in edits:
        row.content = unit
    db.commit()
    return len(edits)


if __name__ == '__main__':
    with Session(engine) as db:
        backup = Path('backups') / f"unit-titles-{datetime.now():%Y%m%d-%H%M%S}.json"
        backup.parent.mkdir(exist_ok=True)
        backup.write_text(json.dumps([row.content for row in db.query(CurriculumUnit).all()], ensure_ascii=False), encoding='utf-8')
        print('Backup:', backup)
        print('Updated titles:', update_titles(db))
