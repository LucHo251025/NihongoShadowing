from typing import List

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from ..crud import roleplay as crud_roleplay
from ..database import get_db
from ..schemas import roleplay as schemas_roleplay
from ..services.ai_limits import ai_turn
from ..services.firebase_auth import require_admin, require_firebase_owner
from ..services.gemini_service import RoleplayAIService, RoleplayAIUnavailable
from ..services.roleplay_review import review_conversation


router = APIRouter(prefix="/roleplay", tags=["Roleplay Contextual"])


@router.post("/scenarios", dependencies=[Depends(require_admin)], response_model=schemas_roleplay.RoleplayScenarioResp)
def create_scenario(
    scenario_req: schemas_roleplay.RoleplayScenarioBase,
    db: Session = Depends(get_db),
):
    return crud_roleplay.create_scenario(db, scenario_req)


@router.get("/scenarios", response_model=List[schemas_roleplay.RoleplayScenarioResp])
def get_scenarios(db: Session = Depends(get_db)):
    return crud_roleplay.get_scenarios(db)


@router.get("/scenarios/{scenario_id}", response_model=schemas_roleplay.RoleplayScenarioResp)
def get_scenario(scenario_id: int, db: Session = Depends(get_db)):
    scenario = crud_roleplay.get_scenario(db, scenario_id)
    if scenario is None:
        raise HTTPException(status_code=404, detail="Scenario not found")
    return scenario


@router.put("/scenarios/{scenario_id}", dependencies=[Depends(require_admin)], response_model=schemas_roleplay.RoleplayScenarioResp)
def update_scenario(
    scenario_id: int,
    scenario_req: schemas_roleplay.RoleplayScenarioBase,
    db: Session = Depends(get_db),
):
    scenario = crud_roleplay.update_scenario(db, scenario_id, scenario_req)
    if scenario is None:
        raise HTTPException(status_code=404, detail="Scenario not found")
    return scenario


@router.delete("/scenarios/{scenario_id}", dependencies=[Depends(require_admin)], status_code=status.HTTP_204_NO_CONTENT)
def delete_scenario(scenario_id: int, db: Session = Depends(get_db)):
    scenario = crud_roleplay.delete_scenario(db, scenario_id)
    if scenario is None:
        raise HTTPException(status_code=404, detail="Scenario not found")
    return None


@router.post("/session", response_model=schemas_roleplay.SessionResp)
def create_session(
    session_req: schemas_roleplay.SessionCreateReq,
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    if crud_roleplay.get_scenario(db, session_req.scenario_id) is None:
        raise HTTPException(status_code=404, detail="Scenario not found")
    return crud_roleplay.create_session(db, session_req, owner)


@router.get("/history", response_model=List[schemas_roleplay.SessionHistoryResp])
def get_chat_history(
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    sessions = crud_roleplay.get_user_sessions(db, owner)
    history = []

    for session in sessions:
        message_count = crud_roleplay.count_session_messages(db, session.id)
        if message_count == 0:
            continue

        last_message = crud_roleplay.get_last_session_message(db, session.id)
        scenario = session.scenario
        history.append(
            {
                "id": session.id,
                "scenario_id": session.scenario_id,
                "mode": session.mode,
                "scenario_title": scenario.title if scenario else "Roleplay",
                "scenario_description": scenario.description if scenario else None,
                "message_count": message_count,
                "last_message": last_message.content if last_message else None,
                "last_role": last_message.role if last_message else None,
                "created_at": session.created_at,
                "last_message_at": last_message.created_at if last_message else None,
            }
        )

    return history


@router.get("/history/{session_id}", response_model=schemas_roleplay.SessionHistoryDetailResp)
def get_chat_history_detail(
    session_id: int,
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    session = crud_roleplay.get_session(db, session_id, owner)
    if not session:
        raise HTTPException(status_code=404, detail="Session not found")

    scenario = session.scenario
    messages = crud_roleplay.get_session_messages(db, session_id)

    return {
        "id": session.id,
        "scenario_id": session.scenario_id,
        "mode": session.mode,
        "scenario_title": scenario.title if scenario else "Roleplay",
        "scenario_description": scenario.description if scenario else None,
        "created_at": session.created_at,
        "messages": messages,
        "review": crud_roleplay.get_session_review(db, session_id, len(messages)),
    }


@router.post("/session/{session_id}/review", response_model=schemas_roleplay.SessionReviewResp)
async def review_session(
    session_id: int,
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    """Nhận xét cả buổi chat; đã nhận xét rồi thì trả lại kết quả cũ, không gọi AI."""
    session = crud_roleplay.get_session(db, session_id, owner)
    if not session or not session.scenario:
        raise HTTPException(status_code=404, detail="Session not found")

    messages = [
        {"role": msg.role, "content": msg.content, "grammar_correction": msg.grammar_correction}
        for msg in crud_roleplay.get_session_messages(db, session_id)
    ]
    if not any(message["role"] == "user" for message in messages):
        raise HTTPException(status_code=409, detail="Bạn chưa nói câu nào để nhận xét.")
    saved = crud_roleplay.get_session_review(db, session_id, len(messages))
    if saved:
        return saved

    title, description, mode = (
        session.scenario.title, session.scenario.description or "", session.mode.value)
    db.rollback()
    try:
        with ai_turn(db, owner, "chat"):
            review = await review_conversation(title, description, mode, messages)
    except RoleplayAIUnavailable as exc:
        raise HTTPException(
            status_code=503,
            detail="Roleplay AI is temporarily unavailable.",
            headers={"Retry-After": str(exc.retry_after_seconds)},
        ) from exc
    crud_roleplay.save_session_review(db, session_id, len(messages), review.model_dump())
    return review


@router.patch("/session/{session_id}/mode", response_model=schemas_roleplay.SessionResp)
def update_mode(
    session_id: int,
    mode_req: schemas_roleplay.SessionModeUpdateReq,
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    session = crud_roleplay.update_session_mode(db, session_id, mode_req.mode, owner)
    if not session:
        raise HTTPException(status_code=404, detail="Session not found")
    return session


@router.post("/chat", response_model=schemas_roleplay.ChatResponseResp)
async def chat_with_ai(
    chat_req: schemas_roleplay.ChatRequestReq,
    db: Session = Depends(get_db),
    owner: str = Depends(require_firebase_owner),
):
    session = crud_roleplay.get_session(db, chat_req.session_id, owner)
    if not session:
        raise HTTPException(status_code=404, detail="Session not found")

    scenario = session.scenario
    if not scenario:
        raise HTTPException(status_code=404, detail="Scenario not found")

    db_messages = crud_roleplay.get_session_messages(db, chat_req.session_id)
    chat_history = [{"role": msg.role, "content": msg.content} for msg in db_messages]

    scenario_title, scenario_desc, mode = scenario.title, scenario.description, session.mode.value
    db.rollback()
    try:
        with ai_turn(db, owner, "chat"):
            ai_response = await RoleplayAIService.generate_reply(
                scenario_title=scenario_title,
                scenario_desc=scenario_desc or "",
                mode=mode,
                conversation_style=chat_req.conversation_style.value,
                chat_history=chat_history,
                user_message=chat_req.message,
            )
    except RoleplayAIUnavailable as exc:
        raise HTTPException(
            status_code=503,
            detail="Roleplay AI is temporarily unavailable.",
            headers={"Retry-After": str(exc.retry_after_seconds)},
        ) from exc

    crud_roleplay.create_message(
        db=db,
        session_id=chat_req.session_id,
        role="user",
        content=chat_req.message,
    )

    grammar_dict = (
        ai_response.grammar_correction.model_dump()
        if ai_response.grammar_correction
        else None
    )

    crud_roleplay.create_message(
        db=db,
        session_id=chat_req.session_id,
        role="assistant",
        content=ai_response.ai_reply,
        grammar_correction=grammar_dict,
        suggestions=ai_response.suggestions,
    )

    db.commit()
    return ai_response
