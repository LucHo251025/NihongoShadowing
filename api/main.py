from fastapi import FastAPI
from .database import engine, Base
from dotenv import load_dotenv

load_dotenv()
from .azure_config import load_secrets
load_secrets()
from . import models
from .models import (
    shadowing_topic,
    shadowing_segment,
    shadowing_result,
    lesson,
    user_progress,
    category,
    segment_topic,
)

Base.metadata.create_all(bind=engine)

from .routers import (
    shadowing_topic as router_topic,
    shadowing_result as router_result,
    lesson as router_lesson,
    vocabulary as router_vocabulary,
    evaluation as router_evaluation,
    pronunciation as router_pronunciation,
    tts as router_tts,
    user_progress as router_progress,
    dictionary as router_dictionary,
    roleplay as router_roleplay,
    admin as router_admin,
    admin_curriculum as router_admin_curriculum,
    upload as router_upload,
    category as router_category,
    segments as router_segments,
    segment_topic as router_segment_topic,
    user_profile as router_profile,
    curriculum as router_curriculum,
    youtube_subtitles as router_youtube_subtitles,
    youtube_check_score as router_youtube_check_score,
    youtube_check_history as router_youtube_check_history,
    youtube_notebook as router_youtube_notebook,
)

app = FastAPI(
    title="Japanese Learning Backend API",
    description="API for Japanese Learning App using FastAPI and MySQL",
    version="1.0.0",
)

# CORS & static files
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from .media_paths import STATIC_DIR, UPLOAD_DIR, LEGACY_UPLOAD_DIR

uploaded_media = StaticFiles(directory=UPLOAD_DIR)
if LEGACY_UPLOAD_DIR.is_dir():
    uploaded_media.all_directories.append(LEGACY_UPLOAD_DIR)
app.mount("/static/uploads", uploaded_media, name="uploads")
app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["Retry-After"],
)

# Register routers
app.include_router(router_topic.router)
app.include_router(router_result.router)
app.include_router(router_lesson.router)
app.include_router(router_vocabulary.router)
app.include_router(router_evaluation.router)
app.include_router(router_pronunciation.router)
app.include_router(router_tts.router)
app.include_router(router_progress.router)
app.include_router(router_dictionary.router)
app.include_router(router_roleplay.router)
app.include_router(router_admin.router)
app.include_router(router_admin_curriculum.router)
app.include_router(router_upload.router)
app.include_router(router_category.router)
app.include_router(router_segments.router)
app.include_router(router_segment_topic.router)
app.include_router(router_profile.router)
app.include_router(router_curriculum.router)
app.include_router(router_youtube_subtitles.router)
app.include_router(router_youtube_check_score.router)
app.include_router(router_youtube_check_history.router)
app.include_router(router_youtube_notebook.router)

@app.get("/")
def read_root():
    return {"message": "Welcome to the Japanese Learning API"}
