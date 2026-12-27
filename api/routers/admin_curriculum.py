"""Read-only view of the roadmap that learners use, for the admin pages."""
from collections import Counter

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.curriculum import CurriculumExercise, CurriculumItem, CurriculumUnit
from ..services.firebase_auth import require_admin

router = APIRouter(
    prefix="/admin/curriculum", tags=["Admin"], dependencies=[Depends(require_admin)]
)

LEVELS = ["N5", "N4", "N3", "N2", "N1"]
KINDS = ["vocab", "kanji", "grammar"]
DRAFT = "draft_auto_partition_not_publishable"


def _state(content: dict) -> str:
    status = content.get("status", "")
    if status.startswith("archived_"):
        return "archived"
    return "draft" if status == DRAFT else "open"


def _order(unit: CurriculumUnit):
    number = unit.id.rsplit("-u", 1)[-1]
    fallback = int(number) if "-u" in unit.id and number.isdigit() else 0
    level = unit.content["level"]
    return (LEVELS.index(level), unit.content.get("sequence", fallback), unit.id)


def _summary(unit: CurriculumUnit, kinds: Counter, exercises: int) -> dict:
    content = unit.content
    active = content.get("active_exercise_ids")
    return {
        "unit_id": unit.id,
        "title_vi": content.get("title_vi") or unit.id,
        "objective_vi": content.get("objective_vi"),
        "level": content["level"],
        "state": _state(content),
        **{kind: kinds[kind] for kind in KINDS},
        "exercises": exercises if active is None else len(active),
    }


def _item(content: dict, item_id: str, unit_id: str) -> dict:
    source = content.get("source") or {}
    meanings = source.get("meanings") or [source.get("meaning")]
    readings = [source.get("reading")]
    if content.get("kind") == "kanji":
        readings = [*(source.get("onyomi") or []), *(source.get("kunyomi") or [])]
    example = next(iter(source.get("examples") or []), {})
    return {
        "item_id": item_id,
        "unit_id": unit_id,
        "kind": content.get("kind"),
        "level": content.get("level"),
        "text": source.get("word") or source.get("character") or source.get("pattern") or item_id,
        "reading": "、".join(value for value in readings if value),
        "meaning_vi": content.get("translation_vi"),
        "meaning_en": "; ".join(value for value in meanings if value),
        "example": example.get("ja"),
    }


def _exercise(content: dict, exercise_id: str, stage: str, active) -> dict:
    options = content.get("options") or []
    texts = {option.get("id"): option.get("text") for option in options}
    return {
        "exercise_id": exercise_id,
        "stage": stage,
        "prompt": content.get("prompt"),
        "sentence_ja": content.get("sentence_ja"),
        "options": [option.get("text") for option in options],
        "answers": [texts.get(key, key) for key in content.get("accepted_answers") or []],
        "explanation_vi": content.get("explanation_vi"),
        "in_use": active is None or exercise_id in active,
    }


@router.get("")
def overview(db: Session = Depends(get_db)):
    kind = CurriculumItem.content["kind"].as_string()
    kinds: dict[str, Counter] = {}
    for unit_id, name, count in (
        db.query(CurriculumItem.unit_id, kind, func.count()).group_by(CurriculumItem.unit_id, kind)
    ):
        kinds.setdefault(unit_id, Counter())[name] = count
    exercises = dict(
        db.query(CurriculumExercise.unit_id, func.count()).group_by(CurriculumExercise.unit_id).all()
    )
    units = [
        _summary(unit, kinds.get(unit.id, Counter()), exercises.get(unit.id, 0))
        for unit in sorted(db.query(CurriculumUnit).all(), key=_order)
    ]
    return {
        "levels": [
            {
                "level": level,
                "units": len(rows),
                "open": sum(row["state"] == "open" for row in rows),
                **{key: sum(row[key] for row in rows) for key in (*KINDS, "exercises")},
            }
            for level in LEVELS
            for rows in [[row for row in units if row["level"] == level]]
        ],
        "units": units,
    }


@router.get("/items")
def items(
    q: str = Query(default="", max_length=100),
    level: str | None = None,
    kind: str | None = None,
    missing_vi: bool = False,
    offset: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: Session = Depends(get_db),
):
    if (level and level not in LEVELS) or (kind and kind not in KINDS):
        raise HTTPException(422, "Unknown level or kind")
    needle = q.strip().casefold()
    found = []
    for item_id, unit_id, content in db.query(
        CurriculumItem.id, CurriculumItem.unit_id, CurriculumItem.content
    ):
        if (level and content.get("level") != level) or (kind and content.get("kind") != kind):
            continue
        if missing_vi and content.get("translation_vi"):
            continue
        row = _item(content, item_id, unit_id)
        if needle and not any(
            needle in (row[key] or "").casefold()
            for key in ("text", "reading", "meaning_vi", "meaning_en")
        ):
            continue
        found.append(row)
    found.sort(key=lambda row: (
        LEVELS.index(row["level"]), KINDS.index(row["kind"]), row["item_id"]
    ))
    return {"total": len(found), "items": found[offset:offset + limit]}


@router.get("/units/{unit_id}")
def unit_detail(unit_id: str, db: Session = Depends(get_db)):
    unit = db.get(CurriculumUnit, unit_id)
    if not unit:
        raise HTTPException(404, "Không tìm thấy chặng này.")
    rows = db.query(CurriculumItem).filter_by(unit_id=unit_id).all()
    exercises = db.query(CurriculumExercise).filter_by(unit_id=unit_id).all()
    active = unit.content.get("active_exercise_ids")
    # Questions that learners see come first, in the order they are served.
    place = {key: index for index, key in enumerate(active or [])}
    exercises.sort(key=lambda row: (place.get(row.id, len(place)), row.stage, row.id))
    kinds = Counter(row.content.get("kind") for row in rows)
    rows.sort(key=lambda row: (KINDS.index(row.content["kind"]), row.id))
    return {
        "unit": _summary(unit, kinds, len(exercises)),
        "items": [_item(row.content, row.id, unit_id) for row in rows],
        "exercises": [_exercise(row.content, row.id, row.stage, active) for row in exercises],
    }
