"""How Japanese text is read, and its sounds one by one."""
import unicodedata

try:
    import pykakasi as _pykakasi
    _kks = _pykakasi.kakasi()
    def _kanji_to_hira(text: str) -> str:
        """Chuyển toàn bộ chuỗi Kanji/Katakana → Hiragana thuần."""
        result = _kks.convert(text)
        return "".join(item["hira"] or item["orig"] for item in result)
    def _reading_parts(text: str) -> list[tuple[str, str]]:
        """Each written word with its reading; the readings join to _kanji_to_hira."""
        return [(item["orig"], item["hira"] or item["orig"]) for item in _kks.convert(text)]
except Exception:
    def _kanji_to_hira(text: str) -> str:
        return text
    def _reading_parts(text: str) -> list[tuple[str, str]]:
        return [(char, char) for char in text]


def _jp_mora_split(text: str) -> list[str]:
    """
    Chia văn bản tiếng Nhật thành danh sách mora.
    Tự động convert Kanji → Hiragana trước khi tách.
    """
    SMALL = set("ぁぃぅぇぉっゃゅょァィゥェォッャュョ")
    PUNCT = set("。、！？!?.,・ー…「」『』【】〔〕（）()")

    text = unicodedata.normalize("NFKC", _kanji_to_hira(text))
    moras = []
    for ch in text:
        if ch in PUNCT or ch.isspace():
            continue
        if ch in SMALL and moras:
            moras[-1] += ch
        else:
            moras.append(ch)
    return moras
