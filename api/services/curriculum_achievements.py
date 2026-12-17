"""Persistent awards based on the required server-graded curriculum."""
from datetime import datetime
from uuid import uuid4
from sqlalchemy.exc import IntegrityError
from ..models.curriculum import CurriculumAchievement, CurriculumUnit, CurriculumProgress, CurriculumAttempt

N5_CODE = 'n5-course-completed-v1'
N5_UNITS = ['n5-u001', *[f'n5-25-u{i:03}' for i in range(2,26)]]


def public_award(row):
    return dict(row.content, id=row.id, code=row.code, earned_at=row.earned_at.isoformat()+'Z')


def award_n5(db, uid):
    from .curriculum_service import stages_for, prerequisite_complete, now
    existing = db.query(CurriculumAchievement).filter_by(uid=uid, code=N5_CODE).first()
    if existing:
        return existing
    units = db.query(CurriculumUnit).filter(CurriculumUnit.id.in_(N5_UNITS)).all()
    if len(units) != len(N5_UNITS) or any(
        u.content.get('level') != 'N5' or
        u.content.get('status') == 'draft_auto_partition_not_publishable' or
        u.content.get('status','').startswith('archived_') for u in units
    ):
        return None
    progress = {p.unit_id:p for p in db.query(CurriculumProgress).filter_by(uid=uid).filter(
        CurriculumProgress.unit_id.in_(N5_UNITS))}
    if any(not all(progress.get(u.id) and progress[u.id].state.get(stage,{}).get('completed') is True
                   for stage in stages_for(u)) for u in units):
        return None
    if db.get(CurriculumUnit,'intro-kana') and not prerequisite_complete(db,uid,'intro-kana'):
        return None
    # Backfill prior completions from recorded activity where available.
    latest = db.query(CurriculumAttempt).filter_by(uid=uid).filter(
        CurriculumAttempt.unit_id.in_(N5_UNITS),
        CurriculumAttempt.stage.in_(['vocab_test','grammar_test','integration'])
    ).order_by(CurriculumAttempt.created_at.desc()).first()
    earned_at = latest.created_at if latest else now()
    acknowledgements = []
    for row in progress.values():
        for value in row.state.values():
            if isinstance(value,dict) and isinstance(value.get('acknowledged_at'),str):
                try:
                    acknowledgements.append(datetime.fromisoformat(value['acknowledged_at'].replace('Z','+00:00')).replace(tzinfo=None))
                except ValueError:
                    pass
    earned_at = max([earned_at,*acknowledgements])
    award = CurriculumAchievement(id=uuid4().hex,uid=uid,code=N5_CODE,earned_at=earned_at,content={
        'level':'N5', 'title_vi':'Huy chương hoàn thành N5',
        'description_vi':'Đã hoàn thành lộ trình học N5 trên TokyoNihongo.',
        'issuer':'TokyoNihongo', 'curriculum_version':'n5-25-v1',
        'required_units':len(N5_UNITS), 'required_unit_ids':N5_UNITS,
    })
    try:
        with db.begin_nested():
            db.add(award)
            db.flush()
    except IntegrityError:
        return db.query(CurriculumAchievement).filter_by(uid=uid,code=N5_CODE).one()
    return award
