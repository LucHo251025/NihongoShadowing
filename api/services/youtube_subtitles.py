from hashlib import sha256
from html import unescape
import re

from .furigana import annotate_text


MAX_SUBTITLE_BYTES = 512 * 1024
MAX_PRACTICE_MS = 10 * 60 * 1000
_SRT_TIME = re.compile(r"(\d{2,}):(\d{2}):(\d{2}),(\d{3})")
_VTT_TIME = re.compile(r"(?:(\d{2,}):)?(\d{2}):(\d{2})\.(\d{3})")
_TIMING = re.compile(r"(\S+)\s+-->\s+(\S+)(?:[ \t]+.*)?")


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
    overlap = any(second["start_ms"] < first["end_ms"]
                  for first, second in zip(cues, cues[1:]))
    for cue in cues:
        cue["tokens"] = [
            {key: token[key] for key in ("text", "reading") if key in token}
            for token in annotate_text(cue["text_ja"], "N5")
        ]
        cue["translation_vi"] = None
    return {
        "video_id": video_id,
        "range": {"start_ms": start_ms, "end_ms": end_ms},
        "transcript": {
            "id": sha256(video_id.encode() + contents).hexdigest(),
            "revision": 1,
            "source": f"uploaded_{extension}",
            "language": "ja",
            "review_status": "unreviewed",
        },
        "cues": cues,
        "has_overlaps": overlap,
    }
