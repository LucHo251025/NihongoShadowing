import hashlib
import os
from functools import partial

from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth import exceptions
from google.auth.transport.requests import Request
from google.oauth2 import id_token


_bearer = HTTPBearer(auto_error=False)


def require_firebase_owner(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> str:
    unauthorized = HTTPException(
        status_code=401,
        detail="A valid Firebase sign-in is required.",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise unauthorized

    allowed_projects = os.getenv(
        "FIREBASE_PROJECT_IDS", "nihongotokyo-e9af2,nihongo-shadowing-98ab5"
    ).split(",")
    try:
        claims = id_token.verify_firebase_token(
            credentials.credentials, partial(Request(), timeout=8)
        )
    except exceptions.TransportError as exc:
        raise HTTPException(status_code=503, detail="Firebase verification unavailable.") from exc
    except (ValueError, exceptions.GoogleAuthError) as exc:
        raise unauthorized from exc

    project = claims.get("aud")
    uid = claims.get("sub")
    if (
        not isinstance(project, str)
        or project not in {value.strip() for value in allowed_projects}
        or claims.get("iss") != f"https://securetoken.google.com/{project}"
        or not isinstance(uid, str)
        or not 0 < len(uid) <= 128
    ):
        raise unauthorized

    return hashlib.sha256(f"{project}:{uid}".encode()).hexdigest()
