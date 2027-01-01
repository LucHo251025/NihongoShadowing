import hashlib
import os

from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth import exceptions
from google.oauth2 import id_token

from .youtube_identity import _firebase_cert_request, youtube_account


_bearer = HTTPBearer(auto_error=False)


def _verified_claims(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> dict:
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
            credentials.credentials, _firebase_cert_request,
            # A computer clock a few seconds behind must not refuse a fresh sign-in.
            clock_skew_in_seconds=10,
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

    return claims


def require_learner(claims: dict = Depends(_verified_claims)) -> str:
    """The Firebase uid that learning progress is stored under."""
    return claims["sub"]


def require_firebase_owner(claims: dict = Depends(_verified_claims)) -> str:
    return hashlib.sha256(f"{claims['aud']}:{claims['sub']}".encode()).hexdigest()


def require_youtube_owner(claims: dict = Depends(_verified_claims)) -> str:
    """The same learner, under the name their YouTube practice is stored."""
    return youtube_account(claims["aud"], claims["sub"])


def require_admin(claims: dict = Depends(_verified_claims)) -> str:
    """Allow only the verified emails in ADMIN_EMAILS; nobody when it is empty."""
    admins = {
        email.strip().casefold()
        for email in os.getenv("ADMIN_EMAILS", "").split(",")
        if email.strip()
    }
    email = claims.get("email")
    if (
        claims.get("email_verified") is not True
        or not isinstance(email, str)
        or email.casefold() not in admins
    ):
        raise HTTPException(403, "Tài khoản này không có quyền quản trị.")
    return email.casefold()
