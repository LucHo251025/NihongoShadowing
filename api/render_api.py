import os
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from .database import Base, engine
from .models.ai_usage import AiUsage
from .models.youtube_check_history import (
    YoutubeCheckAttempt, YoutubeCheckReading, YoutubeTranscriptSnapshot,
)
from .models.youtube_notebook import YoutubeNotebookEntry
from .routers import dictionary, youtube_check_history, youtube_check_score
from .routers import youtube_notebook, youtube_subtitles
from .services.youtube_identity import require_youtube_account


@asynccontextmanager
async def lifespan(app: FastAPI):
    if not any(email.strip() for email in os.getenv("YOUTUBE_TEAM_EMAILS", "").split(",")):
        raise RuntimeError("Set YOUTUBE_TEAM_EMAILS before starting the team API.")
    if engine.url.drivername != "mysql+pymysql" or any(
        engine.url.query.get(flag) != "true"
        for flag in ("ssl_verify_cert", "ssl_verify_identity")
    ):
        raise RuntimeError("Set DATABASE_URL to the cloud MySQL URL with TLS verification.")
    Base.metadata.create_all(bind=engine, tables=[
        YoutubeCheckAttempt.__table__,
        YoutubeCheckReading.__table__,
        YoutubeTranscriptSnapshot.__table__,
        YoutubeNotebookEntry.__table__,
        AiUsage.__table__,
    ])
    yield


app = FastAPI(title="NihongoShadowing Team API", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"https?://(?:localhost|127\.0\.0\.1)(?::\d+)?",
    allow_methods=["GET", "POST", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
)

for router in (
    youtube_subtitles.router,
    youtube_check_score.router,
    youtube_check_history.router,
    youtube_notebook.router,
    dictionary.router,
):
    app.include_router(router, dependencies=[Depends(require_youtube_account)])


@app.get("/healthz")
def health():
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    return {"status": "ok"}
