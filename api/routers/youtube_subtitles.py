from pathlib import PurePath
from typing import Annotated

from fastapi import APIRouter, File, Form, HTTPException, UploadFile

from ..services.youtube_subtitles import MAX_PRACTICE_MS, MAX_SUBTITLE_BYTES, build_transcript


router = APIRouter(prefix="/youtube", tags=["YouTube Shadowing"])


@router.post("/transcript")
def import_transcript(
    file: Annotated[UploadFile, File()],
    video_id: Annotated[str, Form(pattern=r"^[A-Za-z0-9_-]{11}$")],
    start_ms: Annotated[int, Form(ge=0)],
    end_ms: Annotated[int, Form(gt=0)],
):
    if not 0 < end_ms - start_ms <= MAX_PRACTICE_MS:
        raise HTTPException(422, "Đoạn luyện phải dài hơn 0 giây và tối đa 10 phút.")
    extension = PurePath(file.filename or "").suffix.lower().removeprefix(".")
    if extension not in {"srt", "vtt"}:
        raise HTTPException(415, "Hãy chọn file .srt hoặc .vtt.")
    contents = file.file.read(MAX_SUBTITLE_BYTES + 1)
    if len(contents) > MAX_SUBTITLE_BYTES:
        raise HTTPException(413, "File phụ đề vượt quá 512 KiB.")
    try:
        return build_transcript(contents, extension, video_id, start_ms, end_ms)
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
