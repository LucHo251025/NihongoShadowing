"""Pilot API contract for Flutter; no model or client-supplied scores required."""
from copy import deepcopy
import json
from pathlib import Path
from datetime import timedelta
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from sqlalchemy.orm.exc import StaleDataError

from ..database import get_db
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumReview, CurriculumAttempt, CurriculumExercise, CurriculumProgress, CurriculumStudyTime
from ..services import curriculum_service as service
from ..services.curriculum_achievements import award_n5, public_award
from ..models.curriculum import CurriculumAchievement
from ..services.vocabulary_localization import localized_feedback
from ..services.furigana import with_furigana

router = APIRouter(prefix="/curriculum", tags=["Curriculum pilot"])


def reading_assistance(db, unit_id, payload):
    unit = service.unit_or_404(db, unit_id)
    return with_furigana(payload, unit.content['level'])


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


class FlashcardMark(StrictBody):
    item_id: str = Field(min_length=1, max_length=100)
    needs_review: bool


class MistakeMark(StrictBody):
    exercise_id: str = Field(min_length=1, max_length=150)
    marked: bool


class Submission(StrictBody):
    request_id: str = Field(min_length=1, max_length=64)
    exercise_id: str = Field(min_length=1, max_length=150)
    answer: str = Field(min_length=1, max_length=2000)
    hint_used: bool = False
    response_ms: int | None = Field(default=None, ge=0, le=86400000)


class StudyTime(StrictBody):
    event_id: str = Field(min_length=1, max_length=64)
    seconds: int = Field(ge=1, le=30)


@router.post('/study-time')
def record_study_time(body: StudyTime, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    existing = db.query(CurriculumStudyTime).filter_by(uid=uid, event_id=body.event_id).first()
    if existing:
        if existing.seconds != body.seconds:
            raise HTTPException(409, 'event_id already used')
        return {'recorded': True}
    db.add(CurriculumStudyTime(uid=uid, event_id=body.event_id, seconds=body.seconds, created_at=service.now()))
    db.commit()
    return {'recorded': True}


@router.get('/statistics')
def statistics(offset_minutes: int = Query(default=0, ge=-720, le=840), uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    attempts = db.query(CurriculumAttempt).filter_by(uid=uid).all()
    progress = db.query(CurriculumProgress).filter_by(uid=uid).all()
    units = {unit.id: unit for unit in db.query(CurriculumUnit).all()}
    correct = sum(1 for attempt in attempts if attempt.correct)
    today = (service.now() + timedelta(minutes=offset_minutes)).date()
    by_day = [0] * 7
    for attempt in attempts:
        day = (attempt.created_at + timedelta(minutes=offset_minutes)).date()
        index = 6 - (today - day).days
        if attempt.correct and 0 <= index < 7:
            by_day[index] += 10
    completed = 0
    flashcards = 0
    for row in progress:
        unit = units.get(row.unit_id)
        if not unit:
            continue
        state = row.state or {}
        if state.get('flashcards', {}).get('completed'):
            flashcards += len(unit.content.get('vocab_ids', []))
        if all(state.get(stage, {}).get('completed') for stage in service.stages_for(unit)):
            completed += 1
    seconds = sum(row.seconds for row in db.query(CurriculumStudyTime).filter_by(uid=uid).all())
    return {'total_xp': correct * 10, 'lessons_done': completed, 'flashcards_done': flashcards,
            'study_seconds': seconds, 'answers': len(attempts), 'correct_answers': correct,
            'xp_last_7_days': by_day}


@router.get('/practice/n5')
def n5_practice(unit_id: str | None = None, limit: int = Query(default=100, ge=1, le=2000),
                uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    query = db.query(CurriculumExercise).filter_by(stage='jlpt_practice')
    if unit_id:
        query = query.filter_by(unit_id=unit_id)
    total = query.count()
    questions = []
    for row in query.order_by(CurriculumExercise.id).limit(limit).all():
        question = service.public_exercise(row)
        question.pop('translation_vi', None)
        questions.append(question)
    return with_furigana({'level': 'N5', 'official_exam': False, 'complete_mock_exam': False,
            'quality': 'practice_candidates_require_teacher_review', 'missing_sections': ['listening'],
            'missing_item_types': ['orthography', 'paraphrases', 'text_grammar', 'mid_size_reading', 'information_retrieval'],
            'total': total, 'questions': questions}, 'N5')


@router.post('/practice/answers')
def practice_answer(body: Submission, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    old = db.query(CurriculumAttempt).filter_by(uid=uid, request_id=body.request_id).first()
    if old:
        if (old.stage != 'jlpt_practice' or old.exercise_id != body.exercise_id or old.answer != body.answer
                or old.hint_used != body.hint_used):
            raise HTTPException(409, 'request_id already used for another submission')
        return with_furigana(localized_feedback(db, db.get(CurriculumExercise, old.exercise_id), old.result), 'N5')
    exercise = db.get(CurriculumExercise, body.exercise_id)
    if not exercise or exercise.stage != 'jlpt_practice':
        raise HTTPException(404, 'Practice question not found')
    correct, feedback = service.grade(exercise, body.answer)
    result = {'correct': correct, **feedback, 'explanation_vi': exercise.content.get('explanation_vi'),
              'grading_source': 'backend_rules', 'official_jlpt_score': None}
    result = localized_feedback(db, exercise, result)
    db.add(CurriculumAttempt(uid=uid, unit_id=exercise.unit_id, exercise_id=exercise.id,
                            request_id=body.request_id, stage='jlpt_practice', round=1, answer=body.answer,
                            correct=correct, hint_used=body.hint_used, response_ms=body.response_ms,
                            created_at=service.now(), result=result))
    db.commit()
    return with_furigana(result,'N5')


@router.get('/achievements')
def achievements(uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    award_n5(db,uid)
    rows = db.query(CurriculumAchievement).filter_by(uid=uid).order_by(
        CurriculumAchievement.earned_at.desc()).all()
    result = [public_award(row) for row in rows]
    db.commit()
    return result


@router.get("/units")
def list_units(level: str | None = None, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    if level is not None and level not in {"N5", "N4", "N3", "N2", "N1"}:
        raise HTTPException(422, "Unknown level")
    states = {p.unit_id: p.state for p in db.query(CurriculumProgress).filter_by(uid=uid).all()}
    due = {r.unit_id for r in db.query(CurriculumReview).filter_by(uid=uid).filter(CurriculumReview.due_at <= service.now()).all()}
    result = []
    ordered = sorted(db.query(CurriculumUnit).all(), key=lambda u: (
        ['N5', 'N4', 'N3', 'N2', 'N1'].index(u.content['level']),
        u.content.get('sequence', int(u.id.rsplit('-u', 1)[-1]) if '-u' in u.id else 0)))
    for unit in ordered:
        content = unit.content
        if content['status'].startswith('archived_'):
            continue
        if level and content['level'] != level:
            continue
        draft = content['status'] == 'draft_auto_partition_not_publishable'
        unlocked = not draft and all(service.prerequisite_complete(db, uid, key) for key in content.get('prerequisite_unit_ids', []))
        state = states.get(unit.id, {})
        required = service.stages_for(unit)
        stages = [s for s in required if state.get(s, {}).get('completed')]
        current = next((s for s in required if s not in stages), None)
        label = ('Đang biên soạn' if draft else 'Chưa mở' if not unlocked else
                 'Có bài ôn đến hạn' if unit.id in due else 'Hoàn thành' if current is None else
                 'Học tiếp' if unit.id in states else 'Bắt đầu')
        result.append({'unit_id': unit.id, 'title_vi': content['title_vi'], 'level': content['level'],
                       'status': content['status'], 'unlocked': unlocked, 'status_label': label,
                       'completed_stages': stages, 'current_stage': current,
                       'started': unit.id in states, 'review_due': unit.id in due})
        result[-1].update(learning_stages=list(required), lesson_kind=content.get('lesson_kind', 'thematic'), sequence=content.get('sequence'))
    return result


@router.get("/units/{unit_id}")
def get_unit(unit_id: str, db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    content = deepcopy(unit.content)
    policy_file = Path(__file__).resolve().parents[1] / 'data/n5_beginner_learning_policy.json'
    if policy_file.exists():
        content['learning_difficulty'] = json.loads(policy_file.read_text(encoding='utf-8')).get(unit_id)
    return with_furigana({"unit": content, "items": [i.content for i in db.query(CurriculumItem).filter_by(unit_id=unit_id).all()],
            "shadowing_url": f"/curriculum/units/{unit_id}/shadowing"}, content['level'])


@router.get("/units/{unit_id}/shadowing")
def shadowing(unit_id: str, db: Session = Depends(transaction_db)):
    return reading_assistance(db,unit_id,{"content_id": f"{unit_id}:shadowing", **service.unit_or_404(db, unit_id).content["shadowing"]})


@router.get("/units/{unit_id}/progress")
def get_progress(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    service.refresh_legacy_retries(db, uid, unit, row)
    public_state=deepcopy(row.state)
    vocab,finished=service.vocabulary_round(db,uid,unit_id)
    if vocab and not finished:
        public_state['vocab_test']={key:vocab.get(key) for key in ['round','answered','total','bank_total','question_ids','retained_correct']}
    result = {"state": public_state, "next_action": service.decision(db, uid, unit, row.state)}
    if finished:
        result['vocab_test_results']=service.vocabulary_results(db,uid,unit_id)
    db.commit()
    return reading_assistance(db,unit_id,result)


@router.post("/units/{unit_id}/prerequisites")
def prerequisites(unit_id: str, body: KanaReady, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    row.state = {**row.state, "kana_ready": body.kana_ready, "kana_verification": "pilot_self_report"}
    result = {"next_action": service.decision(db, uid, unit, row.state)}
    db.commit()
    return result


@router.post("/units/{unit_id}/flashcard-mark")
def set_flashcard_mark(unit_id: str, body: FlashcardMark, uid: str = Depends(learner),
                       db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    item = db.get(CurriculumItem, body.item_id)
    if (unit.content.get('lesson_kind') == 'kana_foundation'
            or body.item_id not in unit.content['vocab_ids']
            or not item or item.unit_id != unit_id or item.content.get('kind') != 'vocab'):
        raise HTTPException(422, 'Chọn một thẻ từ của bài này')
    row = service.progress(db, uid, unit_id)
    marks = set(row.state.get('flashcard_marks', []))
    if body.needs_review:
        marks.add(body.item_id)
    else:
        marks.discard(body.item_id)
    if sorted(marks) != row.state.get('flashcard_marks', []):
        row.state = {**row.state, 'flashcard_marks': sorted(marks)}
    db.commit()
    return {'flashcard_marks': sorted(marks)}


@router.post("/units/{unit_id}/mistake-mark")
def set_mistake_mark(unit_id: str, body: MistakeMark, uid: str = Depends(learner),
                     db: Session = Depends(transaction_db)):
    service.unit_or_404(db, unit_id)
    wrong_attempt = db.query(CurriculumAttempt).filter_by(
        uid=uid, unit_id=unit_id, exercise_id=body.exercise_id, correct=False).first()
    if wrong_attempt is None:
        raise HTTPException(422, "Chỉ có thể đánh dấu câu đã trả lời sai")
    row = service.progress(db, uid, unit_id)
    marks = set(row.state.get('mistake_marks', []))
    if body.marked:
        marks.add(body.exercise_id)
    else:
        marks.discard(body.exercise_id)
    if sorted(marks) != row.state.get('mistake_marks', []):
        row.state = {**row.state, 'mistake_marks': sorted(marks)}
    db.commit()
    return {'mistake_marks': sorted(marks)}


@router.post("/units/{unit_id}/stages/{stage}/complete")
def acknowledge(unit_id: str, stage: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    if stage == "shadowing_handoff":
        raise HTTPException(409, "Shadowing chưa mở học")
    if stage not in {"flashcards", "grammar_lesson"}:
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
    service.refresh_legacy_retries(db, uid, unit, row)
    service.require_stage(db, uid, unit, row.state, stage)
    if stage not in service.TESTS:
        raise HTTPException(422, "This is not a test stage")
    round_number = row.state.get(stage, {}).get("round", 1)
    bank, selected, current, _, _ = service.test_context(db, uid, unit_id, stage, row.state)
    answered = set(current)
    result = {"round": round_number, "questions": [{**service.public_exercise(e), "answered": e.id in answered}
              for e in selected], "retained_correct": len(bank) - len(selected), "bank_total": len(bank)}
    db.commit()
    return with_furigana(result,unit.content['level'])


@router.post("/units/{unit_id}/answers")
def answer(unit_id: str, body: Submission, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    result=service.submit(db, uid, unit_id, body)
    exercise=db.get(CurriculumExercise,body.exercise_id)
    if exercise.stage=='vocab_test':
        unit = service.unit_or_404(db, unit_id)
        deferred = unit.content.get('lesson_kind') == 'kana_foundation'
        result=service.vocabulary_submission_response(db,uid,unit_id,result,deferred=deferred)
        if deferred and not result.get('round_complete'):
            return result
    return reading_assistance(db,unit_id,result)


@router.get('/units/{unit_id}/stages/vocab_test/results')
def vocabulary_results(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    service.unit_or_404(db,unit_id)
    return reading_assistance(db,unit_id,service.vocabulary_results(db,uid,unit_id))


@router.post("/units/{unit_id}/stages/{stage}/retry")
def retry(unit_id: str, stage: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    row = service.progress(db, uid, unit_id)
    was_failed = row.state.get(stage, {}).get('failed')
    service.refresh_legacy_retries(db, uid, unit, row)
    next_action = service.decision(db, uid, unit, row.state)
    if was_failed and row.state.get(stage, {}).get('completed'):
        db.commit()
        return {"next_action": next_action}
    if next_action.get("action") != "remediate" or next_action.get("stage") != stage:
        raise HTTPException(409, {"next_action": next_action})
    state = deepcopy(row.state)
    bank, _, _, latest, initial = service.test_context(db, uid, unit_id, stage, state)
    remaining = [question.id for question in bank if question.id not in latest
                 or not latest[question.id].correct or latest[question.id].hint_used]
    state[stage] = {"round": state[stage]["round"] + 1, "question_ids": remaining,
                    "first_attempt_accuracy": initial}
    row.state = state
    result = {"next_action": service.decision(db, uid, unit, state)}
    db.commit()
    return result


@router.get("/units/{unit_id}/reviews")
def reviews(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    result = []
    vocab,finished=service.vocabulary_round(db,uid,unit_id)
    # Item IDs are identifiers, not types: kana groups are vocabulary too.
    bank = {stage: service.exercises(db,unit_id,stage)
            for stage in ['vocab_test','grammar_test','grammar_review']}
    for row in db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit_id).order_by(CurriculumReview.due_at).all():
        item = db.get(CurriculumItem,row.item_id)
        stage = 'vocab_test' if item and item.content.get('kind')=='vocab' else 'grammar_test'
        if (unit.content.get('lesson_kind') == 'kana_foundation'
                and vocab and not finished and stage=='vocab_test'):
            continue
        candidates = bank['grammar_review'] + bank[stage] if stage == 'grammar_test' else bank[stage]
        question = next((e for e in candidates if row.item_id in e.content['target_item_ids']),None)
        if question is None:
            raise HTTPException(409, 'Nội dung ôn tập đã thay đổi; chưa có câu hỏi phù hợp với mục đã lưu')
        result.append({"item_id": row.item_id, "weak": row.weak, "due_at": row.due_at.isoformat() + "Z",
                       "due": row.due_at <= service.now(), "repetitions": row.repetitions,
                       "question": service.public_exercise(question)})
        result[-1]=reading_assistance(db,unit_id,result[-1])
    return result


@router.post("/units/{unit_id}/reviews/answers")
def review_answer(unit_id: str, body: Submission, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    return reading_assistance(db,unit_id,service.submit(db, uid, unit_id, body, review=True))


@router.get("/units/{unit_id}/mistakes")
def mistakes(unit_id: str, uid: str = Depends(learner), db: Session = Depends(transaction_db)):
    unit = service.unit_or_404(db, unit_id)
    vocab,finished=service.vocabulary_round(db,uid,unit_id)
    marks = set(service.progress(db, uid, unit_id).state.get('mistake_marks', []))
    return [reading_assistance(db,unit_id,{"exercise_id": a.exercise_id, "target_item_ids": db.get(CurriculumExercise, a.exercise_id).content["target_item_ids"],
             "prompt": db.get(CurriculumExercise, a.exercise_id).content["prompt"],
             "sentence_ja": db.get(CurriculumExercise, a.exercise_id).content.get("sentence_ja"),
             "explanation_vi": localized_feedback(db, db.get(CurriculumExercise,a.exercise_id), a.result).get("explanation_vi"),
             "vocabulary_reason_vi": localized_feedback(db, db.get(CurriculumExercise,a.exercise_id), a.result).get("vocabulary_reason_vi"),
             "completed_sentence_ja": localized_feedback(db, db.get(CurriculumExercise,a.exercise_id), a.result).get("completed_sentence_ja"),
             "accepted_answers": a.result.get("accepted_answers", []),
             "vocabulary_notes": localized_feedback(db, db.get(CurriculumExercise,a.exercise_id), a.result).get("vocabulary_notes",[]),
             "stage": a.stage, "round": a.round, "answer": a.answer,
             "answer_display": a.result.get("answer_display", a.answer), "hint_used": a.hint_used,
             "correct": a.correct, "marked": a.exercise_id in marks,
             "response_ms": a.response_ms, "timestamp": a.created_at.isoformat() + "Z"})
            for a in db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id).filter(
                (CurriculumAttempt.correct.is_(False)) | (CurriculumAttempt.hint_used.is_(True))).order_by(CurriculumAttempt.id).all()
            if not (unit.content.get('lesson_kind') == 'kana_foundation'
                    and vocab and not finished and a.stage=='vocab_test')]
