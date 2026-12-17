from hashlib import sha256
from html import unescape
import re
from typing import Annotated

from pydantic import BaseModel, Field, StringConstraints

from .furigana import annotate_text


MAX_SUBTITLE_BYTES = 512 * 1024
MAX_PRACTICE_MS = 10 * 60 * 1000
_SRT_TIME = re.compile(r"(\d{2,}):(\d{2}):(\d{2}),(\d{3})")
_VTT_TIME = re.compile(r"(?:(\d{2,}):)?(\d{2}):(\d{2})\.(\d{3})")
_TIMING = re.compile(r"(\S+)\s+-->\s+(\S+)(?:[ \t]+.*)?")
SubtitleText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2000)]
Timestamp = Annotated[int, Field(strict=True, ge=0, le=2_147_483_647)]


class ClipRange(BaseModel):
    start_ms: Timestamp
    end_ms: Timestamp


class BilingualCue(ClipRange):
    text_ja: SubtitleText
    translation_vi: SubtitleText


class BilingualCues(BaseModel):
    cues: list[BilingualCue] = Field(max_length=500)


class EditableVersion(BaseModel):
    id: str = Field(pattern=r"^ai_[0-9a-f]{64}$")
    revision: int = Field(strict=True, ge=1, le=2_147_483_646)


class EditedTranscript(BilingualCues):
    video_id: str = Field(pattern=r"^[A-Za-z0-9_-]{11}$")
    range: ClipRange
    transcript: EditableVersion


def generated_transcript_id(video_id: str, start_ms: int, end_ms: int) -> str:
    return "ai_" + sha256(f"{video_id}:{start_ms}:{end_ms}".encode()).hexdigest()


def _milliseconds(value: str, *, vtt: bool) -> int:
    match = (_VTT_TIME if vtt else _SRT_TIME).fullmatch(value)
    if not match:
        raise ValueError
    hours, minutes, seconds, fraction = (int(part or 0) for part in match.groups())
    if minutes >= 60 or seconds >= 60:
        raise ValueError
    return ((hours * 60 + minutes) * 60 + seconds) * 1000 + fraction


def _read_cues(contents: bytes, *, vtt: bool) -> list[dict]:
    try:
        text = contents.decode("utf-8-sig")
    except UnicodeDecodeError as exc:
        raise ValueError("Hãy lưu phụ đề dưới dạng UTF-8 rồi thử lại.") from exc
    text = text.replace("\r\n", "\n").replace("\r", "\n").strip()
    if vtt:
        if not re.fullmatch(r"WEBVTT(?:[ \t].*)?", text.partition("\n")[0]):
            raise ValueError("File VTT thiếu dòng WEBVTT.")
    blocks = re.split(r"\n(?:[ \t]*\n)+", text)
    cues = []
    for block in blocks[1:] if vtt else blocks:
        lines = block.splitlines()
        if not lines or (vtt and re.fullmatch(r"(?:NOTE|STYLE|REGION)(?:[ \t].*)?", lines[0])):
            continue
        index = 0 if "-->" in lines[0] else 1
        cue_id = f"cue_{len(cues) + 1}"
        timing = _TIMING.fullmatch(lines[index].strip()) if index < len(lines) else None
        try:
            if timing is None:
                raise ValueError
            start, end = (_milliseconds(value, vtt=vtt) for value in timing.groups())
            if end <= start:
                raise ValueError
        except ValueError as exc:
            raise ValueError(f"Câu {len(cues) + 1} có mốc thời gian không hợp lệ.") from exc
        body = re.sub(r"<rt\b[^>]*>.*?</rt>", "", "\n".join(lines[index + 1:]),
                      flags=re.IGNORECASE | re.DOTALL)
        body = unescape(re.sub(r"<[^>\n]+>", "", body)).strip()
        if not body or len(body) > 2000:
            raise ValueError(f"Câu {len(cues) + 1} phải có từ 1 đến 2.000 ký tự.")
        cues.append({"id": cue_id, "start_ms": start, "end_ms": end, "text_ja": body})
    return sorted(cues, key=lambda cue: cue["start_ms"])


def build_transcript(contents: bytes, extension: str, video_id: str,
                     start_ms: int, end_ms: int) -> dict:
    cues = [cue for cue in _read_cues(contents, vtt=extension == "vtt")
            if cue["start_ms"] < end_ms and cue["end_ms"] > start_ms]
    if not cues:
        raise ValueError("Đoạn luyện không có lời thoại. Hãy chọn đoạn hoặc file khác.")
    if len(cues) > 500:
        raise ValueError("Đoạn luyện có hơn 500 câu. Hãy chọn đoạn ngắn hơn.")
    return _annotated_transcript(cues, video_id, start_ms, end_ms, {
        "id": sha256(video_id.encode() + contents).hexdigest(),
        "revision": 1,
        "source": f"uploaded_{extension}",
        "review_status": "unreviewed",
    })


def build_bilingual_transcript(
    content: BilingualCues, video_id: str, start_ms: int, end_ms: int,
    revision: int, *, edited: bool = False,
) -> dict:
    if not content.cues:
        raise ValueError("Không có lời thoại tiếng Nhật trong đoạn đã chọn.")
    cues = []
    adjusted = 0
    discarded = 0
    for index, cue in enumerate(content.cues, 1):
        if not start_ms <= cue.start_ms < cue.end_ms <= end_ms:
            if edited:
                raise ValueError(f"Câu {index} có mốc nằm ngoài đoạn luyện hoặc thời lượng không hợp lệ.")
            if cue.end_ms <= cue.start_ms or cue.end_ms <= start_ms or cue.start_ms >= end_ms:
                discarded += 1
                continue
            adjusted += 1
        payload = cue.model_dump()
        if not edited:
            payload['start_ms'] = max(start_ms, cue.start_ms)
            payload['end_ms'] = min(end_ms, cue.end_ms)
        cues.append({"id": f"cue_{index}", **payload})
    if not cues:
        raise ValueError("Không có lời thoại có mốc thời gian hợp lệ trong đoạn đã chọn. Hãy thử đoạn ngắn hơn.")
    cues.sort(key=lambda cue: cue["start_ms"])
    result = _annotated_transcript(cues, video_id, start_ms, end_ms, {
        "id": generated_transcript_id(video_id, start_ms, end_ms),
        "revision": revision,
        "source": "edited" if edited else "gemini_youtube",
        "review_status": "user_edited" if edited else "unreviewed",
    })
    if adjusted or discarded:
        result['timing_adjustments'] = {'clipped': adjusted, 'discarded': discarded}
    return result


def _annotated_transcript(cues: list[dict], video_id: str, start_ms: int,
                          end_ms: int, metadata: dict) -> dict:
    overlap = False
    latest_end = 0
    for cue in cues:
        overlap |= cue["start_ms"] < latest_end
        latest_end = max(latest_end, cue["end_ms"])
        cue["tokens"] = [
            {key: token[key] for key in ("text", "reading") if key in token}
            for token in annotate_text(cue["text_ja"], "N5")
        ]
        cue.setdefault("translation_vi", None)
    return {
        "video_id": video_id,
        "range": {"start_ms": start_ms, "end_ms": end_ms},
        "transcript": {**metadata, "language": "ja"},
        "cues": cues,
        "has_overlaps": overlap,
    }
