"""Run from the repository root: python -m api.scripts.seed_curriculum."""
import json
from copy import deepcopy
from pathlib import Path
from sqlalchemy.orm import Session
from ..database import Base, engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise, CurriculumAttempt, CurriculumProgress

SEED = Path(__file__).resolve().parents[1] / "data/n5_unit1.private.json"


def seed(db, path=SEED, *, upgrade=False):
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
        options = exercise.get("options", [])
        if options:
            keys = [option["id"] for option in options]
            if len(keys) != 4 or len(set(keys)) != 4:
                raise ValueError("Each interactive question needs four distinct options")
            if exercise["type"] == "multiple_choice_cloze":
                if not set(exercise["accepted_answers"]) <= set(keys):
                    raise ValueError("Correct option is missing")
            elif exercise["type"] == "star_order":
                for answer in exercise["accepted_answers"]:
                    if sorted(json.loads(answer)) != sorted(keys):
                        raise ValueError("Invalid sentence ordering")
    if "active_exercise_ids" in unit and set(unit["active_exercise_ids"]) != {e["exercise_id"] for e in payload["exercises"]}:
        raise ValueError("Active exercises do not match seed")
    content = {**unit, "attribution": payload["attribution"], "license": payload["license"]}
    existing = (db.query(CurriculumUnit).filter_by(id=unit["unit_id"]).with_for_update().first()
                if upgrade else db.get(CurriculumUnit, unit["unit_id"]))
    active = db.query(CurriculumAttempt).filter_by(unit_id=unit["unit_id"]).first()
    changes = existing is not None and existing.content != content
    for cls, entries, key in [(CurriculumItem, payload["items"], "item_id"), (CurriculumExercise, payload["exercises"], "exercise_id")]:
        existing_rows = db.query(cls).filter_by(unit_id=unit["unit_id"])
        if cls is CurriculumExercise and existing and "active_exercise_ids" in existing.content:
            existing_rows = existing_rows.filter(cls.id.in_(existing.content["active_exercise_ids"]))
        existing_ids = {row.id for row in existing_rows}
        changes |= existing is not None and existing_ids != {entry[key] for entry in entries}
        for entry in entries:
            old = db.get(cls, entry[key])
            changes |= old is not None and old.content != entry
    if upgrade and changes and existing is not None:
        _upgrade_from_v1(db, existing, payload)
    elif active and changes:
        raise ValueError("Unit has attempts; version content before changing grading data")
    db.merge(CurriculumUnit(id=unit["unit_id"], content=content))
    db.flush()
    for item in payload["items"]:
        db.merge(CurriculumItem(id=item["item_id"], unit_id=unit["unit_id"], content=item))
    for exercise in payload["exercises"]:
        db.merge(CurriculumExercise(id=exercise["exercise_id"], unit_id=unit["unit_id"], stage=exercise["stage"], content=exercise))
    db.commit()
    return {"unit_id": unit["unit_id"], "items": len(ids), "exercises": len(payload["exercises"])}


def _upgrade_from_v1(db, existing, payload):
    """Preserve old questions and attempts, start fresh rounds only for unfinished tests."""
    baseline = json.loads(SEED.with_name("n5_unit1.v1.private.json").read_text(encoding="utf-8"))
    baseline_content = {**baseline["unit"], "attribution": baseline["attribution"], "license": baseline["license"]}
    if existing.content != baseline_content or payload["unit"].get("content_revision") != 2:
        raise ValueError("Only the unchanged v1 pilot can be upgraded to revision 2")
    for cls, entries, key in [(CurriculumItem, baseline["items"], "item_id"),
                              (CurriculumExercise, baseline["exercises"], "exercise_id")]:
        for entry in entries:
            stored = db.get(cls, entry[key])
            if stored is None or stored.content != entry:
                raise ValueError("Stored v1 content differs from baseline; inspect before upgrading")
    for row in db.query(CurriculumProgress).filter_by(unit_id=existing.id).with_for_update():
        state = deepcopy(row.state)
        state["content_revision"] = 2
        for stage in ("vocab_test", "grammar_test", "integration"):
            previous = state.get(stage, {})
            if previous.get("completed"):
                continue
            attempts = db.query(CurriculumAttempt).filter_by(uid=row.uid, unit_id=existing.id, stage=stage).all()
            if previous or attempts:
                last_round = max([previous.get("round", 1)] + [attempt.round for attempt in attempts])
                state[stage] = {"round": last_round + 1, "completed": False}
        row.state = state


if __name__ == "__main__":
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        print(seed(db))
