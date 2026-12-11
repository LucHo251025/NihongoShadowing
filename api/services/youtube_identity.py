from hashlib import sha256
from functools import partial
from time import time

from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth import exceptions
from google.auth.transport.requests import Request
from google.oauth2 import id_token


# Match the Firebase projects configured by the supported Flutter platforms.
PROJECTS = ("nihongotokyo-e9af2", "nihongo-shadowing-98ab5")
youtube_bearer = HTTPBearer(auto_error=False)


def require_youtube_account(credentials: HTTPAuthorizationCredentials | None) -> str:
    invalid = HTTPException(
        401, "Hãy đăng nhập lại để dùng lịch sử YouTube.",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise invalid
    try:
        claims = id_token.verify_firebase_token(
            credentials.credentials, partial(Request(), timeout=8), audience=PROJECTS
        )
    except exceptions.TransportError as error:
        raise HTTPException(503, "Tạm thời không xác thực được tài khoản.") from error
    except (ValueError, exceptions.GoogleAuthError) as error:
        raise invalid from error

    project, uid = claims.get("aud"), claims.get("sub")
    auth_time = claims.get("auth_time")
    if (
        project not in PROJECTS
        or claims.get("iss") != f"https://securetoken.google.com/{project}"
        or not isinstance(uid, str)
        or not 1 <= len(uid) <= 128
        or type(auth_time) is not int
        or not 0 < auth_time <= time()
    ):
        raise invalid
    # The hash also preserves case-sensitive Firebase UIDs on MySQL.
    return sha256(f"{project}\0{uid}".encode()).hexdigest()
