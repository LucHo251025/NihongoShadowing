from typing import Annotated

from fastapi import Header

from api.services.firebase_auth import require_learner


def learner_from_header(x_firebase_uid: Annotated[str, Header()]) -> str:
    return x_firebase_uid


def use_header_learner(app) -> None:
    """Lets a test pick the learner without a real Firebase sign-in."""
    app.dependency_overrides[require_learner] = learner_from_header
