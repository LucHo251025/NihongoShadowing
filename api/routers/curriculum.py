"""Pilot API contract for Flutter; no model or client-supplied scores required."""
from copy import deepcopy
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from sqlalchemy.orm.exc import StaleDataError

from database import get_db
from models.curriculum import CurriculumUnit, CurriculumItem, CurriculumReview, CurriculumAttempt, CurriculumExercise
from services import curriculum_service as service

router = APIRouter(prefix="/curriculum", tags=["Curriculum pilot"])


def learner(x_firebase_uid: Annotated[str, Header(min_length=1, max_length=128)]):
    # Same identity transport as the existing app. Token verification belongs at
    # the deployment auth boundary; this header alone is only suitable for local pilot use.
    if x_firebase_uid.strip().lower() in {"null", "undefined", ""}:
        raise HTTPException(401, "Learner identity required")
    return x_firebase_uid


def transaction_db(db: Session = Depends(get_db)):
    try:
        yield db
    except (IntegrityError, StaleDataError):
        db.rollback()
        raise HTTPException(409, "Concurrent update; retry with the same request_id")
    except Exception:
        db.rollback()
        raise


class StrictBody(BaseModel):
    model_config = ConfigDict(extra="forbid")


class KanaReady(StrictBody):
    kana_ready: bool


class Submission(StrictBody):
    request_id: str = Field(min_length=1, max_length=64)
    exercise_id: str = Field(min_length=1, max_length=150)
    answer: str = Field(min_length=1, max_length=2000)
    hint_used: bool = False
    response_ms: int | None = Field(default=None, ge=0, le=86400000)


@router.get("/units")
def list_units(db: Session = Depends(transaction_db)):
    return [{"unit_id": u.id, "title_vi": u.content["title_vi"], "level": u.content["level"],
             "status": u.content["status"]} for u in db.query(CurriculumUnit).all()]


@router.get("/units/{unit_id}")
def get_unit(unit_id: str, db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    return {"unit": unit.content, "items": [i.content for i in db.query(CurriculumItem).filter_by(unit_id=unit_id).all()],
            "shadowing_url": f"/curriculum/units/{unit_id}/shadowing"}


@router.get("/units/{unit_id}/shadowing")
def shadowing(unit_id: str, db: Session = Depends(transaction_db)):
    return {"content_id": f"{unit_id}:shadowing", **service.unit_or_404(db, unit_id).content["shadowing"]}


@router.get("/units/{unit_id}/progress")
def get_progress(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    result = {"state": row.state, "next_action": service.decision(db, uid, unit, row.state)}
    db.commit()
    return result


@router.post("/units/{unit_id}/prerequisites")
def prerequisites(unit_id: str, body: KanaReady, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    row.state = {**row.state, "kana_ready": body.kana_ready, "kana_verification": "pilot_self_report"}
    result = {"next_action": service.decision(db, uid, unit, row.state)}
    db.commit()
    return result


@router.post("/units/{unit_id}/stages/{stage}/complete")
def acknowledge(unit_id: str, stage: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    if stage not in {"flashcards", "grammar_lesson", "shadowing_handoff"}:
        raise HTTPException(422, "Tests are completed only by the backend grader")
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    if not row.state.get(stage, {}).get("completed"):
        service.require_stage(db, uid, unit, row.state, stage)
        row.state = {**row.state, stage: {"completed": True, "acknowledged_at": service.now().isoformat() + "Z"}}
    result = {"next_action": service.decision(db, uid, unit, row.state)}
    db.commit()
    return result


@router.get("/units/{unit_id}/stages/{stage}/questions")
def questions(unit_id: str, stage: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    service.require_stage(db, uid, unit, row.state, stage)
    if stage not in service.TESTS:
        raise HTTPException(422, "This is not a test stage")
    round_number = row.state.get(stage, {}).get("round", 1)
    answered = {a.exercise_id for a in db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage=stage, round=round_number).all()}
    result = {"round": round_number, "questions": [{**service.public_exercise(e), "answered": e.id in answered}
              for e in service.exercises(db, unit_id, stage)]}
    db.commit()
    return result


@router.post("/units/{unit_id}/answers")
def answer(unit_id: str, body: Submission, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    return service.submit(db, uid, unit_id, body)


@router.post("/units/{unit_id}/stages/{stage}/retry")
def retry(unit_id: str, stage: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    next_action = service.decision(db, uid, unit, row.state)
    if next_action.get("action") != "remediate" or next_action.get("stage") != stage:
        raise HTTPException(409, {"next_action": next_action})
    state = deepcopy(row.state)
    state[stage] = {"round": state[stage]["round"] + 1}
    row.state = state
    result = {"next_action": service.decision(db, uid, unit, state)}
    db.commit()
    return result


@router.get("/units/{unit_id}/reviews")
def reviews(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    service.unit_or_404(db, unit_id)
    result = []
    for row in db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit_id).order_by(CurriculumReview.due_at).all():
        stage = "vocab_test" if row.item_id.startswith("vocab:") else "grammar_test"
        question = next(e for e in service.exercises(db, unit_id, stage) if row.item_id in e.content["target_item_ids"])
        result.append({"item_id": row.item_id, "weak": row.weak, "due_at": row.due_at.isoformat() + "Z",
                       "due": row.due_at <= service.now(), "repetitions": row.repetitions,
                       "question": service.public_exercise(question)})
    return result


@router.post("/units/{unit_id}/reviews/answers")
def review_answer(unit_id: str, body: Submission, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    return service.submit(db, uid, unit_id, body, review=True)


@router.get("/units/{unit_id}/mistakes")
def mistakes(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    service.unit_or_404(db, unit_id)
    return [{"exercise_id": a.exercise_id, "target_item_ids": db.get(CurriculumExercise, a.exercise_id).content["target_item_ids"],
             "prompt": db.get(CurriculumExercise, a.exercise_id).content["prompt"],
             "explanation_vi": a.result.get("explanation_vi"),
             "stage": a.stage, "round": a.round, "answer": a.answer, "hint_used": a.hint_used,
             "correct": a.correct, "response_ms": a.response_ms, "timestamp": a.created_at.isoformat() + "Z"}
            for a in db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id).filter(
                (CurriculumAttempt.correct.is_(False)) | (CurriculumAttempt.hint_used.is_(True))).order_by(CurriculumAttempt.id).all()]
