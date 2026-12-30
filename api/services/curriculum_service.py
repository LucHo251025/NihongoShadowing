"""Rule-based grading; model output never changes scores or progression."""
from copy import deepcopy
from datetime import datetime, timedelta, timezone
from hashlib import sha256
import json
import unicodedata

from fastapi import HTTPException
from sqlalchemy.exc import IntegrityError
from ..models.curriculum import (CurriculumUnit, CurriculumItem, CurriculumExercise,
                               CurriculumProgress, CurriculumAttempt, CurriculumReview)
from .vocabulary_localization import localized_feedback

STAGES = ("flashcards", "vocab_test", "grammar_lesson", "grammar_test", "integration")
TESTS = {"vocab_test", "grammar_test", "integration"}
QUIZ_LIMIT = 15


def stages_for(unit):
    return ('flashcards', 'vocab_test') if unit.content.get('lesson_kind') == 'kana_foundation' else STAGES


def prerequisite_complete(db, uid, key):
    unit = db.get(CurriculumUnit, key)
    if key == 'intro-kana':
        # Old installations have only the self-report flag. Preserve their progress.
        if unit is None:
            return True
        old = db.query(CurriculumProgress).filter_by(uid=uid, unit_id='n5-u001').first()
        if old and (old.state.get('kana_ready') or old.state.get('flashcards', {}).get('completed')):
            return True
    previous = db.query(CurriculumProgress).filter_by(uid=uid, unit_id=key).first()
    return bool(unit and previous and all(previous.state.get(s, {}).get('completed') for s in stages_for(unit)))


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
    if unit.content.get("status") == "draft_auto_partition_not_publishable":
        raise HTTPException(409, "Unit đang biên soạn, chưa mở học")
    if unit.content.get('status', '').startswith('archived_'):
        raise HTTPException(410, 'Unit cũ được thay bằng lộ trình N5 25 bài. Lịch sử học vẫn được giữ.')
    return unit


def _saved_progress(db, uid, unit_id):
    unit = unit_or_404(db, unit_id)
    for prerequisite in unit.content.get('prerequisite_unit_ids', []):
        if not prerequisite_complete(db, uid, prerequisite):
            raise HTTPException(409, {'message': 'Hoàn thành bài trước để mở bài này', 'prerequisite_unit_id': prerequisite})
    return db.query(CurriculumProgress).filter_by(uid=uid, unit_id=unit_id)


def progress_state(db, uid, unit_id):
    """The saved state, for requests that only read: they must not create the row."""
    row = _saved_progress(db, uid, unit_id).first()
    return row.state if row else {}


def progress(db, uid, unit_id):
    saved = _saved_progress(db, uid, unit_id)
    row = saved.first()
    if row is None:
        try:
            with db.begin_nested():
                row = CurriculumProgress(uid=uid, unit_id=unit_id, state={})
                db.add(row)
        except IntegrityError:
            # The app opens a lesson with several requests at once, and another one
            # saved the row first. MySQL needs a locking read to see that row here.
            row = saved.with_for_update(read=True).one()
    return row


def exercises(db, unit_id, stage):
    query = db.query(CurriculumExercise).filter_by(unit_id=unit_id, stage=stage)
    unit = unit_or_404(db, unit_id)
    if "active_exercise_ids" in unit.content:
        query = query.filter(CurriculumExercise.id.in_(unit.content["active_exercise_ids"]))
    return sorted(query.order_by(CurriculumExercise.id).all(),
                  key=lambda row: (row.content.get('lesson_priority',100),row.id))


def public_exercise(row):
    keys = ("exercise_id", "unit_id", "target_item_ids", "type", "prompt", "options",
            "sentence_ja", "translation_vi", "prefix", "suffix", "star_index", "jlpt_item_type", "blanks")
    result = {key: row.content[key] for key in keys if key in row.content}
    if result.get("type") == "multiple_choice_cloze" and "options" in result:
        # Authored positions can follow a pattern. Grading uses option ids, so a
        # stable per-question order hides it without touching saved answers.
        result["options"] = sorted(result["options"], key=lambda option: sha256(
            f"{result.get('exercise_id')}:{option['id']}".encode()).digest())
    return result


def canonical_exercise_id(key, replacements):
    seen = set()
    while key in replacements and key not in seen:
        seen.add(key)
        key = replacements[key]
    return key


def limited_quiz(unit, stage):
    return stage in ('vocab_test', 'grammar_test') and unit.content.get('lesson_kind') != 'kana_foundation'


def test_context(db, uid, unit_id, stage, state):
    """Carry verified answers forward; a retry contains only unresolved questions."""
    bank = exercises(db, unit_id, stage)
    unit = unit_or_404(db, unit_id)
    result = state.get(stage, {})
    # N5's integration bank historically mixed multiple-choice questions with
    # star ordering. The saved completed state is retained; the challenge bank
    # uses only the authored ordering questions.
    star_bank = [q for q in bank if q.content.get('type') == 'star_order']
    star_challenge = (stage == 'integration' and unit.content.get('level') == 'N5'
                      and not unit.content.get('speaking_practice') and star_bank)
    if star_challenge:
        bank = star_bank
    # Only start new quizzes with a shorter bank. Keep saved rounds and their
    # retries intact, even if the published set changes while a learner studies.
    if limited_quiz(unit, stage) and not result and len(bank) > QUIZ_LIMIT:
        # Keep lesson priority while preferring distinct words/patterns.
        seen, unique, extra = set(), [], []
        for question in bank:
            targets = set(question.content['target_item_ids'])
            (unique if targets - seen else extra).append(question)
            seen.update(targets)
        chosen = {q.id for q in (unique + extra)[:QUIZ_LIMIT]}
        bank = [q for q in bank if q.id in chosen]
    bank_ids = {question.id for question in bank}
    replacements = unit.content.get('exercise_replacements',{})
    canonical = lambda key: canonical_exercise_id(key,replacements)
    history_ids = bank_ids | {key for key in replacements if canonical(key) in bank_ids}
    round_number = result.get("round", 1)
    history = db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage=stage).filter(
        CurriculumAttempt.round <= round_number, CurriculumAttempt.exercise_id.in_(history_ids)
    ).order_by(CurriculumAttempt.round, CurriculumAttempt.id).all()
    if "question_ids" in result:
        # A saved round and its earlier attempts define the learner's bank.
        # Publishing extra questions must not reduce mastery or expand a retry.
        snapshot_ids = {canonical(key) for key in result['question_ids']} | {canonical(attempt.exercise_id) for attempt in history}
        if star_challenge and not snapshot_ids.intersection(bank_ids):
            snapshot_ids = bank_ids
        bank = [question for question in bank if question.id in snapshot_ids]
        bank_ids = {question.id for question in bank}
    previous = {canonical(attempt.exercise_id): attempt for attempt in history if attempt.round < round_number}
    if "question_ids" in result:
        selected_ids = {canonical(key) for key in result['question_ids']} & bank_ids
        if star_challenge and not selected_ids:
            selected_ids = bank_ids - {key for key, attempt in previous.items()
                                       if attempt.correct and not attempt.hint_used}
    else:
        # This also supports full-test retry rounds created by the earlier backend.
        selected_ids = bank_ids - {key for key, attempt in previous.items()
                                  if attempt.correct and not attempt.hint_used}
    selected = [question for question in bank if question.id in selected_ids]
    current = {canonical(attempt.exercise_id): attempt for attempt in history
               if attempt.round == round_number and canonical(attempt.exercise_id) in selected_ids}
    latest = {**previous, **current}
    # A due review can repair a failed test answer, including an exercise that
    # has since been replaced. Review round numbers are unrelated to test rounds.
    # Do not count unseen questions, earlier reviews, hints, or another stage.
    reviews = db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage='review').filter(
        CurriculumAttempt.exercise_id.in_(history_ids)
    ).order_by(CurriculumAttempt.id).all()
    reviewed = {canonical(attempt.exercise_id): attempt for attempt in reviews}
    for key, attempt in list(latest.items()):
        review = reviewed.get(key)
        if (review and review.id > attempt.id and review.correct and not review.hint_used
                and (not attempt.correct or attempt.hint_used)):
            latest[key] = review
            if key in current:
                current[key] = review
            elif round_number > 1:
                selected_ids.discard(key)
    selected = [question for question in bank if question.id in selected_ids]
    first_round = min((attempt.round for attempt in history), default=round_number)
    initial = {canonical(attempt.exercise_id): attempt for attempt in history if attempt.round == first_round}
    initial_score = sum(a.correct and not a.hint_used for a in initial.values()) / len(bank)
    return bank, selected, current, latest, initial_score


def test_result(db, uid, unit, stage, state):
    bank, questions, current, latest, initial = test_context(db, uid, unit.id, stage, state)
    tested = {item for question in bank if question.id in latest
              for item in question.content["target_item_ids"]}
    wrong_ids = [question.id for question in bank if question.id not in latest
                 or not latest[question.id].correct or latest[question.id].hint_used]
    wrong_items = {item for question in bank if question.id in wrong_ids
                   for item in question.content["target_item_ids"]}
    expected = set(unit.content["vocab_ids"] if stage == "vocab_test" else unit.content["grammar_ids"]
                   if stage == "grammar_test" else unit.content.get('integration_target_ids', unit.content["vocab_ids"] + unit.content["grammar_ids"]))
    if limited_quiz(unit, stage):
        expected = {item for question in bank for item in question.content['target_item_ids']}
    if (stage == 'integration' and unit.content.get('level') == 'N5'
            and bank and all(q.content.get('type') == 'star_order' for q in bank)):
        expected = {item for question in bank for item in question.content['target_item_ids']}
    score = (sum(a.correct and not a.hint_used for a in current.values()) / len(questions)
             if questions else 1.0)
    mastery = sum(a.correct and not a.hint_used for a in latest.values()) / len(bank)
    finished = len(current) == len(questions)
    passed = finished and score >= 0.8 and mastery >= 0.8 and expected <= tested
    return {
        "round": state.get(stage, {}).get("round", 1), "completed": passed, "failed": finished and not passed,
        "first_attempt_accuracy": initial, "round_accuracy": score, "mastery_accuracy": mastery,
        "tested_item_ids": sorted(tested), "incorrect_item_ids": sorted(wrong_items),
        "incorrect_exercise_ids": wrong_ids, "question_ids": [question.id for question in questions],
        "answered": len(current), "total": len(questions), "bank_total": len(bank),
        "retained_correct": len(bank) - len(questions),
    }


def vocabulary_round(db, uid, unit_id):
    row=db.query(CurriculumProgress).filter_by(uid=uid,unit_id=unit_id).first()
    state=row.state if row else {}
    saved=state.get('vocab_test',{})
    return saved, bool(saved and saved.get('answered',0)==saved.get('total',-1))


def vocabulary_results(db, uid, unit_id):
    saved,finished=vocabulary_round(db,uid,unit_id)
    if not finished:
        raise HTTPException(409,'Hoàn thành tất cả câu hỏi trong lượt trước khi xem kết quả')
    replacements=unit_or_404(db,unit_id).content.get('exercise_replacements',{})
    ids={canonical_exercise_id(key,replacements) for key in saved.get('question_ids',[])}
    attempts=db.query(CurriculumAttempt).filter_by(uid=uid,unit_id=unit_id,stage='vocab_test',
        round=saved.get('round',1)).order_by(CurriculumAttempt.id).all()
    results=[]
    for attempt in attempts:
        if ids and canonical_exercise_id(attempt.exercise_id,replacements) not in ids:continue
        exercise=db.get(CurriculumExercise,attempt.exercise_id)
        feedback=localized_feedback(db,exercise,attempt.result)
        results.append({'exercise_id':attempt.exercise_id,'question':public_exercise(exercise),
                        'answer':attempt.answer,**{key:feedback[key] for key in
                        ['correct','answer_display','accepted_answers','explanation_vi','vocabulary_notes',
                         'vocabulary_reason_vi','completed_sentence_ja'] if key in feedback}})
    return {'feedback_deferred':True,'round_complete':True,'round':saved.get('round',1),
            'stage_result':deepcopy(saved),'round_results':results}


def vocabulary_submission_response(db, uid, unit_id, result, *, deferred):
    saved,finished=vocabulary_round(db,uid,unit_id)
    submitted=result.get('stage_result') or saved
    if not deferred:
        # Only the submission that finished this round can include its summary.
        round_complete = bool(submitted and submitted.get('answered') == submitted.get('total'))
        if round_complete and finished and submitted.get('round',1)==saved.get('round',1):
            result = {**vocabulary_results(db,uid,unit_id), **result}
        return {**result, 'feedback_deferred': False, 'round_complete': round_complete}
    if finished and submitted.get('round',1)==saved.get('round',1):
        return {**vocabulary_results(db,uid,unit_id),'next_action':result['next_action']}
    return {'feedback_deferred':True,'round_complete':False,'saved':True,
            'stage_result':{key:submitted.get(key) for key in ['round','answered','total','bank_total','retained_correct']},
            'next_action':{'action':'vocab_test','stage':'vocab_test','round':submitted.get('round',1)}}


def refresh_legacy_retries(db, uid, unit, row):
    """Reconcile unfinished tests with legacy rounds and later review repairs."""
    state = deepcopy(row.state)
    changed = False
    for stage in TESTS:
        saved = state.get(stage, {})
        if saved and not saved.get("completed"):
            refreshed = test_result(db, uid, unit, stage, state)
            if refreshed == saved:
                continue
            state[stage] = refreshed
            if state[stage]["completed"]:
                for item_id in state[stage]["tested_item_ids"]:
                    if not db.query(CurriculumReview).filter_by(uid=uid, item_id=item_id).first():
                        schedule(db, uid, unit.id, [item_id], True)
            changed = True
    if changed:
        row.state = state


def grade(exercise, answer):
    content = exercise.content
    options = {option["id"]: option["text"] for option in content.get("options", [])}
    kind = content["type"]
    if kind == 'passage_cloze':
        blanks = content['blanks']
        try:
            selected = json.loads(answer)
        except ValueError:
            selected = None
        if not isinstance(selected, list) or len(selected) != len(blanks):
            raise HTTPException(422, 'Chọn một đáp án cho mỗi chỗ trống')
        labels = [{option['id']: option['text'] for option in blank['options']} for blank in blanks]
        if any(not isinstance(key, str) or key not in options for key, options in zip(selected, labels)):
            raise HTTPException(422, 'Chọn đáp án trong các lựa chọn có sẵn')
        expected = json.loads(content['accepted_answers'][0])
        return selected == expected, {
            'answer_display': ' · '.join(f'{i}. {options[key]}' for i, (options, key) in enumerate(zip(labels, selected), 1)),
            'accepted_answers': [' · '.join(f'{i}. {options[key]}' for i, (options, key) in enumerate(zip(labels, expected), 1))],
            'incorrect_blank_indexes': [i for i, (actual, wanted) in enumerate(zip(selected, expected)) if actual != wanted],
        }
    if kind == "multiple_choice_cloze":
        if answer not in options:
            raise HTTPException(422, "Choose one of the provided options")
        correct = answer in content["accepted_answers"]
        expected = content["accepted_answers"][0]
        return correct, {
            "answer_display": options[answer],
            "solution": options[expected],
            "accepted_answers": [options[key] for key in content["accepted_answers"]],
        }
    if kind == "star_order":
        try:
            order = json.loads(answer)
        except (ValueError, TypeError):
            raise HTTPException(422, "Submit the four option IDs as a JSON array")
        if (not isinstance(order, list) or len(order) != len(options)
                or not all(isinstance(key, str) for key in order)
                or len(set(order)) != len(options) or set(order) != set(options)):
            raise HTTPException(422, "Use every fragment exactly once")
        expected = json.loads(content["accepted_answers"][0])
        solution = content["prefix"] + "".join(options[key] for key in expected) + content["suffix"]
        display = content["prefix"] + "".join(options[key] for key in order) + content["suffix"]
        correct = order in [json.loads(value) for value in content["accepted_answers"]]
        return correct, {
            "answer_display": display, "solution": solution, "accepted_answers": [solution],
            "star_answer": options[expected[content["star_index"]]],
        }
    correct = normalize(answer) in {normalize(value) for value in content["accepted_answers"]}
    return correct, {"accepted_answers": content["accepted_answers"], "answer_display": answer}


def decision(db, uid, unit, state):
    due = db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit.id).filter(CurriculumReview.due_at <= now()).all()
    if due:
        return {"action": "review_due", "item_ids": sorted(r.item_id for r in due)}
    if not state.get("kana_ready") and unit.content.get('lesson_kind') != 'kana_foundation' and not (
            db.get(CurriculumUnit, 'intro-kana') and prerequisite_complete(db, uid, 'intro-kana')):
        return {"action": "complete_prerequisites", "unit_ids": ["intro-kana"], "verification": "pilot_self_report"}
    for stage in stages_for(unit):
        current = state.get(stage, {})
        if not current.get("completed"):
            return {"action": "remediate" if current.get("failed") else stage, "stage": stage,
                    "round": current.get("round", 1), "incorrect_item_ids": current.get("incorrect_item_ids", [])}
    return {"action": "session_complete", "long_term_mastery": "not_yet_measured",
            "shadowing_status": "deferred"}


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


def review_questions(db, uid, unit, rows):
    """Pairs of (review, question) for one lesson; the question is None when none fits.

    Letters of an unfinished kana quiz are left out, so a review does not reveal its answers.
    """
    vocab, finished = vocabulary_round(db, uid, unit.id)
    unfinished_kana = unit.content.get('lesson_kind') == 'kana_foundation' and vocab and not finished
    bank = {stage: exercises(db, unit.id, stage) for stage in ('vocab_test', 'grammar_test', 'grammar_review')}
    result = []
    for row in rows:
        # Item IDs are identifiers, not types: kana groups are vocabulary too.
        item = db.get(CurriculumItem, row.item_id)
        vocabulary = bool(item and item.content.get('kind') == 'vocab')
        if unfinished_kana and vocabulary:
            continue
        candidates = bank['vocab_test'] if vocabulary else bank['grammar_review'] + bank['grammar_test']
        result.append((row, next((e for e in candidates if row.item_id in e.content['target_item_ids']), None)))
    return result


def due_questions(db, uid):
    """Every question to review now, across lessons, the longest overdue first.

    One question can cover several due items, so it is listed once. Lessons that
    cannot be answered any more (withdrawn, locked again) are skipped.
    """
    by_unit = {}
    for row in db.query(CurriculumReview).filter_by(uid=uid).filter(CurriculumReview.due_at <= now()).all():
        by_unit.setdefault(row.unit_id, []).append(row)
    found = {}
    for unit_id, rows in by_unit.items():
        try:
            unit = unit_or_404(db, unit_id)
        except HTTPException:
            continue
        if not all(prerequisite_complete(db, uid, key) for key in unit.content.get('prerequisite_unit_ids', [])):
            continue
        for row, question in review_questions(db, uid, unit, rows):
            if question is None:
                continue
            due_at, _, _ = found.get(question.id, (row.due_at, unit, question))
            found[question.id] = (min(due_at, row.due_at), unit, question)
    return [(unit, question) for _, unit, question in
            sorted(found.values(), key=lambda entry: (entry[0], entry[2].id))]


def submit(db, uid, unit_id, body, review=False):
    unit = unit_or_404(db, unit_id)
    existing = db.query(CurriculumAttempt).filter_by(uid=uid, request_id=body.request_id).first()
    if existing:
        if (existing.unit_id != unit_id or existing.exercise_id != body.exercise_id or existing.answer != body.answer
                or existing.hint_used != body.hint_used or (existing.stage == "review") != review):
            raise HTTPException(409, "request_id already used for a different submission")
        return localized_feedback(db, db.get(CurriculumExercise, existing.exercise_id), existing.result)
    exercise = db.get(CurriculumExercise, body.exercise_id)
    if not exercise or exercise.unit_id != unit_id:
        raise HTTPException(404, "Exercise not found in this unit")
    if exercise.id not in unit.content.get("active_exercise_ids", [exercise.id]):
        raise HTTPException(409, "Exercise content was updated; reload the lesson")
    correct, feedback = grade(exercise, body.answer)
    row = progress(db, uid, unit_id)
    refresh_legacy_retries(db, uid, unit, row)
    state = deepcopy(row.state)
    stage = "review" if review else exercise.stage
    if review:
        targets = exercise.content["target_item_ids"]
        pending = db.query(CurriculumReview).filter_by(uid=uid, unit_id=unit_id).filter(
            CurriculumReview.item_id.in_(targets), CurriculumReview.due_at <= now()).all()
        if not pending or exercise.stage not in {"vocab_test", "grammar_test", "grammar_review"}:
            raise HTTPException(409, "Use a due review question")
        # Also version-lock review writes against concurrent requests.
        state["review_events"] = state.get("review_events", 0) + 1
        round_number = state["review_events"]
    else:
        require_stage(db, uid, unit, state, stage)
        round_number = state.get(stage, {}).get("round", 1)
        _, selected, current, _, _ = test_context(db, uid, unit_id, stage, state)
        if exercise.id not in {question.id for question in selected}:
            raise HTTPException(409, "This question is already mastered; answer the remaining questions")
        if exercise.id in current:
            raise HTTPException(409, 'Question already answered in this round; reuse its request_id')
        previous = db.query(CurriculumAttempt).filter_by(uid=uid, unit_id=unit_id, stage=stage,
            round=round_number, exercise_id=exercise.id).first()
        if previous:
            raise HTTPException(409, "Question already answered in this round; reuse its request_id")
    eligible = correct and not body.hint_used
    timestamp = now()
    attempt = CurriculumAttempt(uid=uid, unit_id=unit_id, exercise_id=exercise.id, request_id=body.request_id,
        stage=stage, round=round_number, answer=body.answer, correct=correct, hint_used=body.hint_used,
        response_ms=body.response_ms, created_at=timestamp, result={})
    db.add(attempt)
    db.flush()
    if review:
        schedule(db, uid, unit_id, [entry.item_id for entry in pending], eligible)
        row.state = state
        refresh_legacy_retries(db, uid, unit, row)
        state = deepcopy(row.state)
    else:
        state[stage] = test_result(db, uid, unit, stage, state)
        passed = state[stage]["completed"]
        if not eligible:
            targets = exercise.content['target_item_ids']
            if not body.hint_used and 'blank_target_ids' in exercise.content:
                targets = [exercise.content['blank_target_ids'][i] for i in feedback['incorrect_blank_indexes']]
            schedule(db, uid, unit_id, set(targets), False)
        elif passed:
            # Successful tests schedule the first review, without advancing spaced repetitions.
            for item_id in state[stage]["tested_item_ids"]:
                if not db.query(CurriculumReview).filter_by(uid=uid, item_id=item_id).first():
                    schedule(db, uid, unit_id, [item_id], True)
    row.state = state
    db.flush()
    if unit_id == 'n5-25-u025' and all(state.get(s, {}).get('completed') for s in stages_for(unit)):
        from .curriculum_achievements import award_n5
        award_n5(db,uid)
    result = {"correct": correct, "counts_for_score": eligible, "grading_source": "backend_rules",
        **feedback,
        "explanation_vi": exercise.content.get("explanation_vi", "Đối chiếu cách đọc trên thẻ từ."),
        "stage_result": state.get(stage), "next_action": decision(db, uid, unit, state)}
    result = localized_feedback(db, exercise, result)
    attempt.result = result
    db.commit()
    return result
