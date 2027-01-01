from hashlib import sha256
import os
import re
from threading import Lock
from time import monotonic, time
from typing import Annotated

from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth import exceptions
from google.auth.transport.requests import Request
from google.oauth2 import id_token


# Match the Firebase projects configured by the supported Flutter platforms.
PROJECTS = ("nihongotokyo-e9af2", "nihongo-shadowing-98ab5")
youtube_bearer = HTTPBearer(auto_error=False)
_cert_lock = Lock()
_cert_cache = None


def _firebase_cert_request(url, method="GET", **kwargs):
    # Google's public certificates carry a cache lifetime. Token claims and
    # signatures are still checked by google-auth on every request.
    global _cert_cache
    with _cert_lock:
        now = monotonic()
        if _cert_cache is not None:
            cached_url, expires, response = _cert_cache
            if url == cached_url and now < expires:
                return response
        response = Request()(url, method=method, timeout=8, **kwargs)
        if response.status == 200:
            max_age = re.search(r"(?:^|,)\s*max-age=(\d+)", response.headers.get("Cache-Control", ""))
            if max_age:
                age = response.headers.get("Age", "0")
                remaining = int(max_age[1]) - (int(age) if age.isdecimal() else 0)
                _cert_cache = (url, now + max(0, min(remaining, 3600)), response)
        return response


def youtube_account(project: str, uid: str) -> str:
    """The name YouTube practice is stored under."""
    # The hash also preserves case-sensitive Firebase UIDs on MySQL.
    return sha256(f"{project}\0{uid}".encode()).hexdigest()


def require_youtube_account(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(youtube_bearer)],
) -> str:
    invalid = HTTPException(
        401, "Hãy đăng nhập lại để dùng tính năng YouTube.",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise invalid
    try:
        claims = id_token.verify_firebase_token(
            credentials.credentials, _firebase_cert_request, audience=PROJECTS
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
    team_emails = {
        email.strip().casefold()
        for email in os.getenv("YOUTUBE_TEAM_EMAILS", "").split(",")
        if email.strip()
    }
    email = claims.get("email")
    if team_emails and (
        claims.get("email_verified") is not True
        or not isinstance(email, str)
        or email.casefold() not in team_emails
    ):
        raise HTTPException(403, "Tài khoản này chưa có quyền dùng YouTube trên máy chủ nhóm.")
    return youtube_account(project, uid)
