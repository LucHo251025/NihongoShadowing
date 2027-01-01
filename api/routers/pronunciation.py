from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from ..database import get_db
from ..services.firebase_auth import require_firebase_owner, require_youtube_owner
from ..services.pronunciation import pronunciation_profile


router = APIRouter(prefix="/pronunciation", tags=["Pronunciation profile"])


@router.get("/profile")
def read_profile(
    owner: str = Depends(require_firebase_owner),
    youtube_owner: str = Depends(require_youtube_owner),
    db: Session = Depends(get_db),
):
    return pronunciation_profile(db, owner, youtube_owner)
