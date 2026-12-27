from datetime import datetime, timezone
from typing import List

from fastapi import APIRouter, Depends, HTTPException, status, Body
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload

from ..database import get_db
from ..models.segment_topic import SegmentTopic
from ..models.category import Category
from ..models.shadowing_segment import ShadowingSegment, ShadowingSegmentProgress
from ..services.firebase_auth import require_admin, require_firebase_owner
from ..schemas.segment_topic import SegmentTopicCreate, SegmentTopic as SegTopicSchema
from ..schemas.shadowing_segment import ShadowingSegment as SegSchema

router = APIRouter(prefix="/segment-topics", tags=["Segment Topics"])


def _load(seg_topic_id: int, db: Session) -> SegmentTopic:
    st = (
        db.query(SegmentTopic)
        .options(
            joinedload(SegmentTopic.categories),
            joinedload(SegmentTopic.segments),
        )
        .filter(SegmentTopic.id == seg_topic_id)
        .first()
    )
    if not st:
        raise HTTPException(404, "SegmentTopic not found")
    return st


@router.get("/", response_model=List[SegTopicSchema])
def get_all(db: Session = Depends(get_db)):
    """Lấy tất cả Segment Topics kèm categories và segments."""
    return (
        db.query(SegmentTopic)
        .options(
            joinedload(SegmentTopic.categories),
            joinedload(SegmentTopic.segments),
        )
        .order_by(SegmentTopic.id)
        .all()
    )


class PracticedSegment(BaseModel):
    accuracy: int = Field(ge=50, le=100)
    fluency: int = Field(ge=0, le=100)
    prosody: int = Field(ge=0, le=100)
    passed: bool


@router.get("/progress")
def topic_progress(uid: str = Depends(require_firebase_owner), db: Session = Depends(get_db)):
    practiced = (
        db.query(
            ShadowingSegment.segment_topic_id.label("topic_id"),
            func.count(ShadowingSegmentProgress.segment_id).label("practiced"),
            func.max(ShadowingSegmentProgress.practiced_at).label("last_practiced"),
        )
        .join(ShadowingSegmentProgress, ShadowingSegmentProgress.segment_id == ShadowingSegment.id)
        .filter(ShadowingSegmentProgress.uid == uid)
        .group_by(ShadowingSegment.segment_topic_id)
        .subquery()
    )
    rows = (
        db.query(SegmentTopic.id, SegmentTopic.title, practiced.c.practiced,
                 func.count(ShadowingSegment.id).label("total"))
        .join(practiced, practiced.c.topic_id == SegmentTopic.id)
        .join(ShadowingSegment, ShadowingSegment.segment_topic_id == SegmentTopic.id)
        .group_by(SegmentTopic.id, SegmentTopic.title, practiced.c.practiced, practiced.c.last_practiced)
        .order_by(practiced.c.last_practiced.desc(), SegmentTopic.id)
        .all()
    )
    return [dict(row._mapping) for row in rows]


@router.get("/{seg_topic_id}/progress")
def practiced_segments(seg_topic_id: int, uid: str = Depends(require_firebase_owner), db: Session = Depends(get_db)):
    rows = (
        db.query(ShadowingSegmentProgress)
        .join(ShadowingSegment)
        .filter(ShadowingSegment.segment_topic_id == seg_topic_id, ShadowingSegmentProgress.uid == uid)
        .all()
    )
    return [
        {"segment_id": row.segment_id, "accuracy": row.accuracy, "fluency": row.fluency,
         "prosody": row.prosody, "passed": row.passed}
        for row in rows
    ]


@router.put("/{seg_topic_id}/progress/{seg_id}", status_code=status.HTTP_204_NO_CONTENT)
def save_practiced_segment(seg_topic_id: int, seg_id: int, body: PracticedSegment,
                           uid: str = Depends(require_firebase_owner), db: Session = Depends(get_db)):
    segment = db.get(ShadowingSegment, seg_id)
    if segment is None or segment.segment_topic_id != seg_topic_id:
        raise HTTPException(404, "Segment not found in this topic")

    values = {**body.model_dump(), "practiced_at": datetime.now(timezone.utc).replace(tzinfo=None)}
    key = (uid, seg_id)
    row = db.get(ShadowingSegmentProgress, key)
    if row is None:
        db.add(ShadowingSegmentProgress(uid=uid, segment_id=seg_id, **values))
        try:
            db.commit()
            return None
        except IntegrityError:
            db.rollback()
            row = db.get(ShadowingSegmentProgress, key)
            if row is None:
                raise
    for field, value in values.items():
        setattr(row, field, value)
    db.commit()


@router.get("/{seg_topic_id}", response_model=SegTopicSchema)
def get_one(seg_topic_id: int, db: Session = Depends(get_db)):
    return _load(seg_topic_id, db)


@router.post("/", dependencies=[Depends(require_admin)], response_model=SegTopicSchema, status_code=status.HTTP_201_CREATED)
def create(body: SegmentTopicCreate, db: Session = Depends(get_db)):
    """Tạo mới một Segment Topic."""
    st = SegmentTopic(**body.model_dump())
    db.add(st)
    db.commit()
    db.refresh(st)
    return _load(st.id, db)


@router.put("/{seg_topic_id}", dependencies=[Depends(require_admin)], response_model=SegTopicSchema)
def update(seg_topic_id: int, body: SegmentTopicCreate, db: Session = Depends(get_db)):
    """Cập nhật title/description/image của Segment Topic."""
    st = _load(seg_topic_id, db)
    for k, v in body.model_dump(exclude_unset=True).items():
        setattr(st, k, v)
    db.commit()
    return _load(seg_topic_id, db)


@router.delete("/{seg_topic_id}", dependencies=[Depends(require_admin)], status_code=status.HTTP_204_NO_CONTENT)
def delete(seg_topic_id: int, db: Session = Depends(get_db)):
    """Xoá Segment Topic (cascade xoá liên kết segment -> NULL)."""
    st = db.query(SegmentTopic).filter(SegmentTopic.id == seg_topic_id).first()
    if not st:
        raise HTTPException(404, "SegmentTopic not found")
    db.delete(st)
    db.commit()
    return None




@router.put("/{seg_topic_id}/set-categories", dependencies=[Depends(require_admin)])
def set_categories(
    seg_topic_id: int,
    category_ids: List[int] = Body(..., description="Danh sách category_id cần gán (ghi đè)"),
    db: Session = Depends(get_db),
):
    """Ghi đè toàn bộ categories cho một Segment Topic."""
    st = db.query(SegmentTopic).filter(SegmentTopic.id == seg_topic_id).first()
    if not st:
        raise HTTPException(404, "SegmentTopic not found")
    cats = db.query(Category).filter(Category.id.in_(category_ids)).all() if category_ids else []
    st.categories = cats
    db.commit()
    return {"message": "Categories updated", "count": len(cats)}




@router.get("/{seg_topic_id}/segments", response_model=List[SegSchema])
def get_segments(seg_topic_id: int, db: Session = Depends(get_db)):
    """Lấy tất cả segments thuộc một Segment Topic."""
    _load(seg_topic_id, db)
    return (
        db.query(ShadowingSegment)
        .filter(ShadowingSegment.segment_topic_id == seg_topic_id)
        .order_by(ShadowingSegment.order_index, ShadowingSegment.id)
        .all()
    )


@router.put("/{seg_topic_id}/assign-segment/{seg_id}", dependencies=[Depends(require_admin)])
def assign_segment(seg_topic_id: int, seg_id: int, db: Session = Depends(get_db)):
    """Gán một shadowing segment vào segment topic này."""
    _load(seg_topic_id, db)
    seg = db.query(ShadowingSegment).filter(ShadowingSegment.id == seg_id).first()
    if not seg:
        raise HTTPException(404, "Segment not found")
    seg.segment_topic_id = seg_topic_id
    db.commit()
    return {"message": "Assigned"}


@router.put("/{seg_topic_id}/remove-segment/{seg_id}", dependencies=[Depends(require_admin)])
def remove_segment(seg_topic_id: int, seg_id: int, db: Session = Depends(get_db)):
    """Gỡ một shadowing segment ra khỏi segment topic (set null)."""
    seg = db.query(ShadowingSegment).filter(
        ShadowingSegment.id == seg_id,
        ShadowingSegment.segment_topic_id == seg_topic_id,
    ).first()
    if not seg:
        raise HTTPException(404, "Segment not found in this topic")
    seg.segment_topic_id = None
    db.commit()
    return {"message": "Removed"}
