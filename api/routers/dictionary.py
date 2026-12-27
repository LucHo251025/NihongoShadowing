"""
Dictionary Router — Từ điển Nhật - Việt.

Fix: Dùng 1 httpx.AsyncClient duy nhất cho toàn bộ request.
     Dịch song song có giới hạn (TRANSLATE_CONCURRENCY) để không quá tải Google Translate.
     Kết quả tra cứu được lưu đệm trong bộ nhớ (SEARCH_CACHE_TTL).
     Giới hạn 5 entry + 3 sense đầu để tăng tốc độ phản hồi.

Endpoints:
  GET /dictionary/search?q=<keyword>
  GET /dictionary/kanji/{char}
"""

import asyncio
import re
import time
from collections import OrderedDict

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query

from ..services.firebase_auth import require_learner

router = APIRouter(
    prefix="/dictionary", tags=["Dictionary"], dependencies=[Depends(require_learner)]
)

JISHO_BASE  = "https://jisho.org/api/v1/search/words"
KANJI_BASE  = "https://kanjiapi.dev/v1/kanji"
GTRANS_URL  = "https://translate.googleapis.com/translate_a/single"


MAX_ENTRIES      = 8
MAX_SENSES       = 4
TRANSLATE_TIMEOUT = 6.0
JISHO_TIMEOUT    = 12.0
KANJI_TIMEOUT    = 10.0
TRANSLATE_CONCURRENCY = 4
SEARCH_CACHE_TTL = 30 * 60
SEARCH_CACHE_SIZE = 256

# Jisho answers in 2-6 s, so repeated searches are served from memory.
_search_cache: "OrderedDict[tuple[str, int], tuple[float, dict]]" = OrderedDict()


def _cache_get(key: tuple[str, int]) -> dict | None:
    hit = _search_cache.get(key)
    if hit is None:
        return None
    stored_at, value = hit
    if time.monotonic() - stored_at > SEARCH_CACHE_TTL:
        _search_cache.pop(key, None)
        return None
    _search_cache.move_to_end(key)
    return value


def _cache_put(key: tuple[str, int], value: dict) -> None:
    _search_cache[key] = (time.monotonic(), value)
    _search_cache.move_to_end(key)
    while len(_search_cache) > SEARCH_CACHE_SIZE:
        _search_cache.popitem(last=False)





_POS_MAP: dict[str, str] = {
    "Noun":                                "Danh từ",
    "Suru verb":                           "Động từ する",
    "Godan verb":                          "Động từ nhóm 1",
    "Godan verb with ru ending":           "Động từ nhóm 1 (ru)",
    "Ichidan verb":                        "Động từ nhóm 2",
    "Transitive verb":                     "Ngoại động từ",
    "Intransitive verb":                   "Nội động từ",
    "i-adjective":                         "Tính từ い",
    "na-adjective":                        "Tính từ な",
    "I-adjective (keiyoushi)":             "Tính từ い",
    "Na-adjective (keiyodoshi)":           "Tính từ な",
    "Adverb":                              "Phó từ",
    "Adverb taking the 'to' particle":     "Phó từ (と)",
    "Conjunction":                         "Liên từ",
    "Particle":                            "Trợ từ",
    "Prefix":                              "Tiền tố",
    "Suffix":                              "Hậu tố",
    "Expression":                          "Thành ngữ",
    "Interjection":                        "Thán từ",
    "Pronoun":                             "Đại từ",
    "Numeric":                             "Số từ",
    "Counter":                             "Từ đếm",
    "Wikipedia definition":                "Wikipedia",
    "Place":                               "Địa danh",
    "Usually written using kana alone":    "Thường viết bằng kana",
    "Expressions (phrases, clauses, etc.)": "Cụm từ, mẫu câu",
    "Adverbial noun":                      "Danh từ dùng như phó từ",
    "Temporal noun":                       "Danh từ chỉ thời gian",
    "Noun - used as a suffix":             "Danh từ (dùng như hậu tố)",
    "Noun - used as a prefix":             "Danh từ (dùng như tiền tố)",
    "Noun which may take the genitive case particle 'no'": "Danh từ (có thể đi với の)",
    "Suru verb - included":                "Động từ する",
    "Suru verb - special class":           "Động từ する (đặc biệt)",
    "Kuru verb - special class":           "Động từ 来る",
    "Ichidan verb - zuru verb (alternative form of -jiru verbs)": "Động từ nhóm 2 (ずる)",
    "Auxiliary verb":                      "Trợ động từ",
    "Auxiliary adjective":                 "Tính từ bổ trợ",
    "Auxiliary":                           "Trợ từ bổ trợ",
    "Pre-noun adjectival":                 "Từ bổ nghĩa cho danh từ",
    "Adjective (keiyoushi) - yoi/ii class": "Tính từ い (いい/よい)",
    "Copula":                              "Từ nối (だ/です)",
    "Proper noun":                         "Danh từ riêng",
}


def _pos_vi(pos_en: str) -> str:
    if pos_en in _POS_MAP:
        return _POS_MAP[pos_en]
    # Jisho names each godan ending separately, e.g. "Godan verb with 'ku' ending".
    match = re.fullmatch(r"Godan verb with '(\w+)' ending(?: \(.*\))?", pos_en)
    if match:
        return f"Động từ nhóm 1 ({match.group(1)})"
    return pos_en





# "để" ở đây là một phần của từ, không phải "để" dịch từ "to".
_KEEP_DE = re.compile(r"để (?:lại|mắt|ý|dành|tâm|bụng|tang)\b", re.IGNORECASE)


def _tidy_meaning(en: str, vi: str) -> str:
    """Bỏ chữ "để" thừa khi dịch động từ: "to see" → "để xem" → "xem"."""
    vi = vi.strip()
    if en.startswith("to ") and vi.lower().startswith("để ") and not _KEEP_DE.match(vi):
        return vi[3:].lstrip()
    return vi


# Giới từ phụ như "to leave (for)" làm Google dịch sai thành "để lại (cho)".
_LONE_PREPOSITION = re.compile(
    r"\s*\((?:for|from|to|towards?|with|at|in|on|of|by|into|onto|up|out|off)\)", re.IGNORECASE)
# "counter" đứng riêng bị dịch thành "quầy" (hàng) thay vì từ đếm.
_COUNTER_FOR = re.compile(r"^counter for\b", re.IGNORECASE)
# Dấu phẩy nằm ngoài ngoặc: "treo (áo, tranh), móc" → "treo (áo, tranh)" và "móc".
_OUTER_COMMA = re.compile(r",\s*(?![^()]*\))")


def _split_meanings(en_defs: list[str], vi: str) -> list[str]:
    """Tách dòng đã dịch của một nhóm nghĩa thành từng nghĩa, bỏ nghĩa trùng."""
    if any(_OUTER_COMMA.search(en) for en in en_defs):
        # Bản thân nghĩa có dấu phẩy nên không biết tách ở đâu.
        parts = [vi]
    else:
        parts = _OUTER_COMMA.split(vi)
    verb = "to " if en_defs[0].startswith("to ") else ""
    unique: dict[str, str] = {}
    for part in parts:
        part = _tidy_meaning(verb, part)
        # Google dịch "to rent" thành "cho thuê", ngược nghĩa với 借りる.
        if part.lower() == "cho thuê" and "to rent" in en_defs:
            part = "thuê"
        if part:
            unique.setdefault(part.lower(), part)
    return list(unique.values())


async def _translate_groups(
    client: httpx.AsyncClient, groups: list[list[str]]
) -> list[list[str]] | None:
    """
    Dịch từng nhóm nghĩa, mỗi nhóm một dòng, để các từ trong nhóm làm rõ nghĩa
    cho nhau: "sound" đứng một mình thành "âm thanh", đứng cạnh "safe, secure"
    thì thành "ổn định". Trả về None khi không dịch được.
    """
    lines = [
        ", ".join(_COUNTER_FOR.sub("used to count", _LONE_PREPOSITION.sub("", en)) for en in group)
        for group in groups
    ]
    translated = await _try_translate(client, lines)
    if translated is None:
        return None
    return [_split_meanings(group, vi) if group else []
            for group, vi in zip(groups, translated)]


async def _try_translate(client: httpx.AsyncClient, texts: list[str]) -> list[str] | None:
    """
    Dịch một list string sang tiếng Việt bằng 1 request, mỗi phần tử một dòng.
    Trả về None khi không dịch được.
    """
    if not texts:
        return []

    # Nối bằng " || " khiến Google coi cả chuỗi là một câu ("to eat" → "đi ăn").
    lines  = [" ".join(t.split()) for t in texts]
    joined = "\n".join(lines)
    if not joined.strip():
        return texts

    try:
        resp = await client.get(
            GTRANS_URL,
            params={
                "client": "gtx",
                "sl":     "en",
                "tl":     "vi",
                "dt":     "t",
                "q":      joined,
            },
            headers={"User-Agent": "Mozilla/5.0"},
            timeout=TRANSLATE_TIMEOUT,
        )
        if resp.status_code == 200:
            data        = resp.json()
            raw_vi      = "".join(part[0] for part in data[0] if part[0])
            parts       = raw_vi.split("\n")
            # Lệch số dòng thì không biết nghĩa nào ứng với dòng nào.
            if len(parts) == len(lines):
                return [_tidy_meaning(en, vi) for en, vi in zip(lines, parts)]
    except Exception:
        pass

    return None





# Jisho trộn thêm tên riêng: 学校 có địa danh "Gakkou" và bài Wikipedia "School".
_NAME_TYPES = {"Wikipedia definition", "Place"}


_VULGAR_TAG = "Vulgar expression or word"


def _without_vulgar(items: list[dict]) -> list[dict]:
    """Bỏ nghĩa tục (kể cả ở từ thường như 出る); từ chỉ có nghĩa tục thì bỏ cả từ."""
    clean = []
    for item in items:
        senses = item.get("senses", [])
        kept = [sense for sense in senses if _VULGAR_TAG not in sense.get("tags", [])]
        # Còn lại toàn tên riêng (bài Wikipedia về chính nghĩa tục đó) thì cũng bỏ.
        if len(kept) < len(senses) and all(
            not _NAME_TYPES.isdisjoint(sense.get("parts_of_speech", [])) for sense in kept
        ):
            continue
        clean.append({**item, "senses": kept})
    return clean


def _dictionary_senses(senses: list[dict]) -> list[dict]:
    """Bỏ mục tên riêng nếu từ đã có nghĩa từ điển."""
    real = [sense for sense in senses
            if _NAME_TYPES.isdisjoint(sense.get("parts_of_speech", []))]
    return real or senses


async def _parse_and_translate(raw: dict, client: httpx.AsyncClient) -> tuple[list[dict], bool]:
    """
    Xử lý các entry Jisho với 1 client chung.
    Mỗi entry gộp nghĩa thành 1 request dịch; các entry dịch song song
    (tối đa TRANSLATE_CONCURRENCY request cùng lúc), giữ nguyên thứ tự.
    Trả về (entries, đã dịch được hết hay chưa).
    """
    items     = _without_vulgar(raw.get("data", []))[:MAX_ENTRIES]
    semaphore = asyncio.Semaphore(TRANSLATE_CONCURRENCY)
    failed    = False

    async def parse_item(item: dict) -> dict:
        nonlocal failed
        japanese  = item.get("japanese", [])
        word      = japanese[0].get("word",    "") if japanese else ""
        reading   = japanese[0].get("reading", "") if japanese else ""
        jlpt      = item.get("jlpt",       [])
        is_common = item.get("is_common",   False)

        senses_raw = _dictionary_senses(item.get("senses", []))[:MAX_SENSES]
        en_groups  = [sense.get("english_definitions", []) for sense in senses_raw]

        async with semaphore:
            vi_groups = await _translate_groups(client, en_groups)
        if vi_groups is None:
            failed    = True
            vi_groups = en_groups

        senses_out = []
        for i, sense in enumerate(senses_raw):
            pos_en  = sense.get("parts_of_speech", [])
            en_defs = sense.get("english_definitions", [])

            senses_out.append({
                "parts_of_speech_vi":  [_pos_vi(p) for p in pos_en],
                "parts_of_speech_en":  pos_en,
                "vi_definitions":       vi_groups[i],
                "english_definitions":  en_defs,
                "tags":                 sense.get("tags",         []),
                "info":                 sense.get("info",         []),
                "see_also":             sense.get("see_also",     []),
                "restrictions":         sense.get("restrictions", []),
            })

        return {
            "word":      word,
            "reading":   reading,
            "is_common": is_common,
            "jlpt":      jlpt,
            "senses":    senses_out,
            "japanese":  japanese,
        }

    entries = list(await asyncio.gather(*(parse_item(item) for item in items)))
    return entries, not failed






@router.get("/search")
async def search_word(
    q:    str = Query(..., min_length=1, description="Từ khóa tìm kiếm"),
    page: int = Query(1, ge=1),
):
    """
    Tìm kiếm từ điển Nhật - Việt.
    Hỗ trợ: Kanji, Hiragana, Katakana, Romaji, tiếng Anh.
    Nghĩa tự động dịch sang tiếng Việt.
    """
    cache_key = (q.strip().lower(), page)
    cached = _cache_get(cache_key)
    if cached is not None:
        return cached

    async with httpx.AsyncClient(timeout=JISHO_TIMEOUT) as client:
        try:
            resp = await client.get(
                JISHO_BASE,
                params={"keyword": q, "page": page},
                headers={"User-Agent": "TokyoNihongoApp/1.0"},
            )
        except httpx.RequestError as exc:
            raise HTTPException(status_code=503,
                                detail=f"Không kết nối được Jisho: {exc}")

        if resp.status_code != 200:
            raise HTTPException(status_code=502,
                                detail=f"Jisho API lỗi {resp.status_code}")

        raw     = resp.json()
        entries, translated = await _parse_and_translate(raw, client)

    result = {
        "keyword": q,
        "page":    page,
        "total":   len(raw.get("data", [])),
        "entries": entries,
    }
    # Only cache complete answers: a failed translation leaves English text.
    if entries and translated:
        _cache_put(cache_key, result)
    return result


@router.get("/kanji/{character}")
async def get_kanji_detail(character: str):
    """
    Chi tiết 1 chữ Kanji: âm on/kun, nghĩa Việt, số nét, JLPT.
    """
    if len(character) != 1:
        raise HTTPException(status_code=400, detail="Chỉ tra được 1 ký tự Kanji.")

    async with httpx.AsyncClient(timeout=KANJI_TIMEOUT) as client:
        try:
            resp = await client.get(f"{KANJI_BASE}/{character}")
        except httpx.RequestError as exc:
            raise HTTPException(status_code=503,
                                detail=f"Lỗi kết nối KanjiAPI: {exc}")

        if resp.status_code == 404:
            raise HTTPException(status_code=404,
                                detail=f"Không tìm thấy kanji '{character}'")
        if resp.status_code != 200:
            raise HTTPException(status_code=502, detail="KanjiAPI lỗi")

        data        = resp.json()
        meanings_en = data.get("meanings", [])
        groups      = await _translate_groups(client, [meanings_en]) if meanings_en else [[]]
        meanings_vi = meanings_en if groups is None else groups[0]

    return {
        "kanji":        data.get("kanji"),
        "grade":        data.get("grade"),
        "stroke_count": data.get("stroke_count"),
        "meanings_en":  meanings_en,
        "meanings_vi":  meanings_vi,
        "kun_readings": data.get("kun_readings", []),
        "on_readings":  data.get("on_readings",  []),
        "jlpt":         data.get("jlpt"),
        "unicode":      data.get("unicode"),
    }