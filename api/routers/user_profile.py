from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from ..database import get_db
from ..schemas import user_profile as schemas
from ..crud import user_profile as crud
from ..services.firebase_auth import require_learner

router = APIRouter(
    prefix="/profile",
    tags=["User Profile"],
)


@router.get("/", response_model=schemas.UserProfile)
def get_user_profile(
    uid: str = Depends(require_learner),
    db: Session = Depends(get_db),
):
    """Lấy thông tin profile người dùng bao gồm cấp độ JLPT đã chọn."""
    profile = crud.get_profile(db, user_firebase_id=uid)
    if profile is None:

        return schemas.UserProfile(user_firebase_id=uid, jlpt_level=None)
    return profile


@router.put("/level", response_model=schemas.UserProfile)
def update_user_level(
    body: schemas.UserProfileUpdate,
    uid: str = Depends(require_learner),
    db: Session = Depends(get_db),
):
    """Cập nhật hoặc đặt mới cấp độ JLPT cho user trong database."""
    return crud.upsert_profile_level(db, user_firebase_id=uid, jlpt_level=body.jlpt_level)