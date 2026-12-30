from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..models.roleplay import (
    RoleplayMessage,
    RoleplayScenario,
    RoleplaySession,
    RoleplaySessionOwner,
    RoleplaySessionReview,
)
from ..schemas.roleplay import RoleplayScenarioBase, SessionCreateReq


def get_scenarios(db: Session):
    return db.query(RoleplayScenario).all()


def get_scenario(db: Session, scenario_id: int):
    return db.query(RoleplayScenario).filter(RoleplayScenario.id == scenario_id).first()


def create_scenario(db: Session, scenario_req: RoleplayScenarioBase):
    db_scenario = RoleplayScenario(
        title=scenario_req.title,
        description=scenario_req.description,
        icon_url=scenario_req.icon_url,
    )
    db.add(db_scenario)
    db.commit()
    db.refresh(db_scenario)
    return db_scenario


def update_scenario(db: Session, scenario_id: int, scenario_req: RoleplayScenarioBase):
    db_scenario = get_scenario(db, scenario_id)
    if db_scenario is None:
        return None

    db_scenario.title = scenario_req.title
    db_scenario.description = scenario_req.description
    db_scenario.icon_url = scenario_req.icon_url
    db.commit()
    db.refresh(db_scenario)
    return db_scenario


def delete_scenario(db: Session, scenario_id: int):
    db_scenario = get_scenario(db, scenario_id)
    if db_scenario:
        db.delete(db_scenario)
        db.commit()
    return db_scenario


def create_session(db: Session, session_req: SessionCreateReq, owner: str):
    db_session = RoleplaySession(
        scenario_id=session_req.scenario_id,
        mode=session_req.mode,
    )
    db.add(db_session)
    db.flush()
    db.add(RoleplaySessionOwner(session_id=db_session.id, firebase_owner=owner))
    db.commit()
    db.refresh(db_session)
    return db_session


def _owned_sessions(db: Session, owner: str):
    return db.query(RoleplaySession).join(RoleplaySessionOwner).filter(
        RoleplaySessionOwner.firebase_owner == owner
    )


def get_session(db: Session, session_id: int, owner: str):
    return _owned_sessions(db, owner).filter(RoleplaySession.id == session_id).first()


def update_session_mode(db: Session, session_id: int, mode: str, owner: str):
    db_session = get_session(db, session_id, owner)
    if db_session:
        db_session.mode = mode
        db.commit()
        db.refresh(db_session)
    return db_session


def get_session_messages(db: Session, session_id: int):
    return (
        db.query(RoleplayMessage)
        .filter(RoleplayMessage.session_id == session_id)
        .order_by(RoleplayMessage.created_at.asc(), RoleplayMessage.id.asc())
        .all()
    )


def get_user_sessions(db: Session, owner: str):
    return (
        _owned_sessions(db, owner)
        .order_by(RoleplaySession.created_at.desc())
        .all()
    )


def get_last_session_message(db: Session, session_id: int):
    return (
        db.query(RoleplayMessage)
        .filter(RoleplayMessage.session_id == session_id)
        .order_by(RoleplayMessage.created_at.desc(), RoleplayMessage.id.desc())
        .first()
    )


def count_session_messages(db: Session, session_id: int):
    return (
        db.query(RoleplayMessage)
        .filter(RoleplayMessage.session_id == session_id)
        .count()
    )


def create_message(
    db: Session,
    session_id: int,
    role: str,
    content: str,
    grammar_correction: dict = None,
    suggestions: list = None,
):
    db_msg = RoleplayMessage(
        session_id=session_id,
        role=role,
        content=content,
        grammar_correction=grammar_correction,
        suggestions=suggestions,
    )
    db.add(db_msg)


def get_session_review(db: Session, session_id: int, message_count: int) -> dict | None:
    """The saved review, unless the conversation went on after it was written."""
    review = db.get(RoleplaySessionReview, session_id)
    return review.content if review and review.message_count == message_count else None


def save_session_review(db: Session, session_id: int, message_count: int, content: dict):
    db.merge(RoleplaySessionReview(
        session_id=session_id, message_count=message_count, content=content))
    try:
        db.commit()
    except IntegrityError:  # another request saved its review first
        db.rollback()
