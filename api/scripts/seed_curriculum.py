"""Run from api: python -m scripts.seed_curriculum. Safe to run repeatedly."""
import json
from pathlib import Path
from sqlalchemy.orm import Session
from database import Base, engine
from models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumAttempt

SEED = Path(__file__).resolve().parents[1] / "data/n5_unit1.private.json"


def seed(db, path=SEED):
    payload = json.loads(path.read_text(encoding="utf-8"))
    unit = payload["unit"]
    if unit["unit_id"] != "n5-u001" or unit["status"] != "authored_pilot_requires_teacher_review":
        raise ValueError("Only the authored pilot can be imported")
    ids = set(unit["vocab_ids"] + unit["grammar_ids"])
    if ids != {i["item_id"] for i in payload["items"]}:
        raise ValueError("Incomplete unit items")
    for stage, expected in [("vocab_test", set(unit["vocab_ids"])), ("grammar_test", set(unit["grammar_ids"])), ("integration", ids)]:
        group = [e for e in payload["exercises"] if e.get("stage") == stage]
        if not group or set().union(*(set(e["target_item_ids"]) for e in group)) != expected:
            raise ValueError(f"Incomplete exercise coverage: {stage}")
    for exercise in payload["exercises"]:
        if exercise["unit_id"] != unit["unit_id"] or not exercise.get("accepted_answers"):
            raise ValueError("Non-deterministic or foreign exercise")
    content = {**unit, "attribution": payload["attribution"], "license": payload["license"]}
    existing = db.get(CurriculumUnit, unit["unit_id"])
    active = db.query(CurriculumAttempt).filter_by(unit_id=unit["unit_id"]).first()
    changes = existing is not None and existing.content != content
    for cls, entries, key in [(CurriculumItem, payload["items"], "item_id"), (CurriculumExercise, payload["exercises"], "exercise_id")]:
        existing_ids = {row.id for row in db.query(cls).filter_by(unit_id=unit["unit_id"])}
        changes |= existing is not None and existing_ids != {entry[key] for entry in entries}
        for entry in entries:
            old = db.get(cls, entry[key])
            changes |= old is not None and old.content != entry
    if active and changes:
        raise ValueError("Unit has attempts; version content before changing grading data")
    db.merge(CurriculumUnit(id=unit["unit_id"], content=content))
    db.flush()
    for item in payload["items"]:
        db.merge(CurriculumItem(id=item["item_id"], unit_id=unit["unit_id"], content=item))
    for exercise in payload["exercises"]:
        db.merge(CurriculumExercise(id=exercise["exercise_id"], unit_id=unit["unit_id"], stage=exercise["stage"], content=exercise))
    db.commit()
    return {"unit_id": unit["unit_id"], "items": len(ids), "exercises": len(payload["exercises"])}


if __name__ == "__main__":
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        print(seed(db))
