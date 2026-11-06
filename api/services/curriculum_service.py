"""Rule-based grading; model output never changes scores or progression."""
from copy import deepcopy
from datetime import datetime, timedelta, timezone
import unicodedata

from fastapi import HTTPException
from models.curriculum import (CurriculumUnit, CurriculumExercise, CurriculumProgress,
                               CurriculumAttempt, CurriculumReview)

STAGES = ("flashcards", "vocab_test", "grammar_lesson", "grammar_test", "integration", "shadowing_handoff")
TESTS = {"vocab_test", "grammar_test", "integration"}


def now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


def normalize(answer):
    value = unicodedata.normalize("NFKC", answer).strip()
    value = value.replace("、", ",").replace("，", ",")
    # Kana input variants are accepted; semantic particles and internal punctuation stay.
    value = "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in value)
    return "".join(value.split()).rstrip("。.!！?？")


def unit_or_404(db, unit_id):
    unit = db.get(CurriculumUnit, unit_id)
    if not unit:
        raise HTTPException(404, "Unit not found; run scripts.seed_curriculum first")
    return unit


def progress(db, uid, unit_id):
    row = db.query(CurriculumProgress).filter_by(uid=uid, unit_id=unit_id).first()
    if row is None:
        row = CurriculumProgress(uid=uid, unit_id=unit_id, state={})
        db.add(row)
        db.flush()
    return row


def exercises(db, unit_id, stage):
    return db.query(CurriculumExercise).filter_by(unit_id=unit_id, stage=stage).order_by(CurriculumExercise.id).all()


def public_exercise(row):
    return {key: row.content[key] for key in ("exercise_id", "unit_id", "target_item_ids", "type", "prompt")}


def decision(db, uid, unit, state):
    due = db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit.id).filter(CurriculumReview.due_at <= now()).all()
    if due:
        return {"action": "review_due", "item_ids": sorted(r.item_id for r in due)}
    if not state.get("kana_ready"):
        return {"action": "complete_prerequisites", "unit_ids": ["intro-kana"], "verification": "pilot_self_report"}
    for stage in STAGES:
        current = state.get(stage, {})
        if not current.get("completed"):
            return {"action": "remediate" if current.get("failed") else stage, "stage": stage,
                    "round": current.get("round", 1), "incorrect_item_ids": current.get("incorrect_item_ids", [])}
    return {"action": "session_complete", "long_term_mastery": "not_yet_measured",
            "shadowing_status": unit.content["shadowing"]["status"]}


def require_stage(db, uid, unit, state, stage):
    action = decision(db, uid, unit, state)
    if action.get("stage") != stage or action["action"] == "remediate":
        raise HTTPException(409, {"message": "Follow next_action", "next_action": action})


def schedule(db, uid, unit_id, targets, correct):
    for item_id in targets:
        row = db.query(CurriculumReview).filter_by(uid=uid, item_id=item_id).first()
        if row is None:
            row = CurriculumReview(uid=uid, unit_id=unit_id, item_id=item_id, repetitions=0)
            db.add(row)
        if correct:
            row.repetitions = min(row.repetitions + 1, 4)
            row.weak = False
            days = [1, 3, 7, 14][row.repetitions - 1]
        else:
            row.repetitions = 0
            row.weak = True
            days = 1
        row.due_at = now() + timedelta(days=days)


def submit(db, uid, unit_id, body, review=False):
    unit = unit_or_404(db, unit_id)
    existing = db.query(CurriculumAttempt).filter_by(uid=uid, request_id=body.request_id).first()
    if existing:
        if (existing.unit_id != unit_id or existing.exercise_id != body.exercise_id or existing.answer != body.answer
                or existing.hint_used != body.hint_used or (existing.stage == "review") != review):
            raise HTTPException(409, "request_id already used for a different submission")
        return existing.result
    exercise = db.get(CurriculumExercise, body.exercise_id)
    if not exercise or exercise.unit_id != unit_id:
        raise HTTPException(404, "Exercise not found in this unit")
    row = progress(db, uid, unit_id)
    state = deepcopy(row.state)
    stage = "review" if review else exercise.stage
    if review:
        targets = exercise.content["target_item_ids"]
        pending = db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit_id).filter(
            CurriculumReview.item_id.in_(targets), CurriculumReview.due_at <= now()).all()
        if not pending or exercise.stage not in {"vocab_test", "grammar_test"}:
            raise HTTPException(409, "Use a due review question")
        # Also version-lock review writes against concurrent requests.
        state["review_events"] = state.get("review_events", 0) + 1
        round_number = state["review_events"]
    else:
        require_stage(db, uid, unit, state, stage)
        round_number = state.get(stage, {}).get("round", 1)
        previous = db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage=stage,
            round=round_number, exercise_id=exercise.id).first()
        if previous:
            raise HTTPException(409, "Question already answered in this round; reuse its request_id")
    correct = normalize(body.answer) in {normalize(a) for a in exercise.content["accepted_answers"]}
    eligible = correct and not body.hint_used
    timestamp = now()
    attempt = CurriculumAttempt(uid=uid, unit_id=unit_id, exercise_id=exercise.id, request_id=body.request_id,
        stage=stage, round=round_number, answer=body.answer, correct=correct, hint_used=body.hint_used,
        response_ms=body.response_ms, created_at=timestamp, result={})
    db.add(attempt)
    db.flush()
    if review:
        schedule(db, uid, unit_id, exercise.content["target_item_ids"], eligible)
    else:
        attempts = db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage=stage, round=round_number).all()
        questions = exercises(db, unit_id, stage)
        tested = set().union(*(set(db.get(CurriculumExercise, a.exercise_id).content["target_item_ids"]) for a in attempts))
        wrong = set().union(*(set(db.get(CurriculumExercise, a.exercise_id).content["target_item_ids"])
            for a in attempts if not a.correct or a.hint_used)) if any(not a.correct or a.hint_used for a in attempts) else set()
        expected = set(unit.content["vocab_ids"] if stage == "vocab_test" else unit.content["grammar_ids"]
            if stage == "grammar_test" else unit.content["vocab_ids"] + unit.content["grammar_ids"])
        score = sum(a.correct and not a.hint_used for a in attempts) / len(questions)
        finished = len(attempts) == len(questions)
        passed = finished and score >= 0.8 and expected <= tested
        state[stage] = {"round": round_number, "completed": passed, "failed": finished and not passed,
            "first_attempt_accuracy": score, "tested_item_ids": sorted(tested), "incorrect_item_ids": sorted(wrong),
            "answered": len(attempts), "total": len(questions)}
        if not eligible:
            schedule(db, uid, unit_id, exercise.content["target_item_ids"], False)
        elif passed:
            # Successful tests schedule the first review, without advancing spaced repetitions.
            for item_id in expected:
                if not db.query(CurriculumReview).filter_by(uid=uid, item_id=item_id).first():
                    schedule(db, uid, unit_id, [item_id], True)
    row.state = state
    db.flush()
    result = {"correct": correct, "counts_for_score": eligible, "grading_source": "backend_rules",
        "accepted_answers": exercise.content["accepted_answers"],
        "explanation_vi": exercise.content.get("explanation_vi", "Đối chiếu cách đọc trên thẻ từ."),
        "stage_result": state.get(stage), "next_action": decision(db, uid, unit, state)}
    attempt.result = result
    db.commit()
    return result
