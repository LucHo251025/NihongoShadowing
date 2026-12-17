"""Reading assistance by vocabulary level, independent of grading and AI keys."""
from functools import lru_cache
import json
from pathlib import Path
import re
from zipfile import ZipFile
from janome.tokenizer import Tokenizer

KANJI = re.compile(r'[\u3400-\u4dbf\u4e00-\u9fff々〆]')
KANA_READING = re.compile(r'^[ぁ-ゖー]+$')
LEVELS = ('N5', 'N4', 'N3', 'N2', 'N1')


def hiragana(text):
    return ''.join(chr(ord(c)-0x60) if 'ァ' <= c <= 'ヶ' else c for c in text)


@lru_cache(maxsize=1)
def vocabulary_levels():
    """Keep homographs separate by reading (今日: きょう vs こんにち)."""
    words = {}
    path = Path(__file__).resolve().parents[1] / 'data/curriculum_dataset.zip'
    with ZipFile(path) as archive:
        for line in archive.read('items.jsonl').decode('utf-8').splitlines():
            item = json.loads(line)
            if item.get('kind') != 'vocab': continue
            source = item['source']
            word, reading, level = source.get('word'), hiragana(source.get('reading', '')), item['level']
            if not word or not reading or level not in LEVELS: continue
            entries = words.setdefault(word, {})
            old = entries.get(reading)
            if old is None or LEVELS.index(level) < LEVELS.index(old):
                entries[reading] = level
    return words


@lru_cache(maxsize=1)
def tokenizer():
    return Tokenizer()


def should_show(course_level, word_level):
    return course_level in ('N5', 'N4') or (course_level == 'N3' and word_level == 'N3')


def ruby_parts(surface, reading, level):
    """Put readings over kanji only; leave okurigana on the baseline."""
    chunks = re.findall(r'[\u3400-\u4dbf\u4e00-\u9fff々〆]+|[^\u3400-\u4dbf\u4e00-\u9fff々〆]+', surface)
    offset, result = 0, []
    for i, chunk in enumerate(chunks):
        if not KANJI.search(chunk):
            kana = hiragana(chunk)
            if not reading.startswith(kana, offset):
                return [{'text': surface, 'reading': reading, 'level': level}]
            offset += len(kana)
            result.append({'text': chunk})
            continue
        next_kana = hiragana(chunks[i+1]) if i+1 < len(chunks) else ''
        end = reading.find(next_kana, offset+1) if next_kana else len(reading)
        if end < 0:
            return [{'text': surface, 'reading': reading, 'level': level}]
        result.append({'text': chunk, 'reading': reading[offset:end], 'level': level})
        offset = end
    if offset != len(reading):
        return [{'text': surface, 'reading': reading, 'level': level}]
    return result


def _word_level(surface, base, reading, lexicon):
    # A verb stem may also be a higher-level noun: 読みます belongs to
    # 読む (N5), not 読み (N3). Prefer the morphological lemma.
    entries = lexicon.get(base, {}) if base != surface else lexicon.get(surface, {})
    if not entries: entries = lexicon.get(surface, {})
    if reading in entries:
        return entries[reading]
    # A conjugated stem can be shorter than the dictionary reading.
    matches = [level for kana, level in entries.items() if kana.startswith(reading)]
    if matches: return min(matches, key=LEVELS.index)
    # Godan stems change their final kana (申す→申し); the lemma still
    # identifies the vocabulary level when all its readings agree.
    levels = set(entries.values())
    return next(iter(levels)) if len(levels) == 1 else None


@lru_cache(maxsize=8192)
def annotate_text(text, course_level):
    if not KANJI.search(text) or course_level not in ('N5', 'N4', 'N3'):
        return [{'text': text}]
    lexicon = vocabulary_levels()
    tokens = list(tokenizer().tokenize(text))
    result, offset, i = [], 0, 0
    while i < len(tokens):
        token = tokens[i]
        surface, reading, base, take = token.surface, hiragana(token.reading), token.base_form, 1
        # Prefer a vocabulary compound to levels of its individual characters.
        for count in range(min(6, len(tokens)-i), 1, -1):
            joined = ''.join(t.surface for t in tokens[i:i+count])
            if joined not in lexicon: continue
            combined = hiragana(''.join(t.reading for t in tokens[i:i+count]))
            if combined in lexicon[joined]:
                surface, reading, base, take = joined, combined, joined, count
                break
        start = text.find(surface, offset)
        if start < 0:
            return [{'text': text}]  # Preserve the original text on tokenizer mismatch.
        if start > offset: result.append({'text': text[offset:start]})
        level = _word_level(surface, base, reading, lexicon)
        if KANJI.search(surface) and KANA_READING.fullmatch(reading) and should_show(course_level, level):
            result.extend(ruby_parts(surface, reading, level))
        else:
            result.append({'text': surface})
        offset = start + len(surface)
        i += take
    if offset < len(text): result.append({'text': text[offset:]})
    return result


def with_furigana(payload, course_level):
    """Annotate only the public payload passed here; never scan private answers."""
    annotations = {}
    reading_questions = set()
    def visit(value):
        if isinstance(value, str) and KANJI.search(value):
            parts = annotate_text(value, course_level)
            annotations[value] = parts
        elif isinstance(value, dict):
            if value.get('jlpt_item_type') == 'kanji_reading' and isinstance(value.get('sentence_ja'), str):
                reading_questions.add(value['sentence_ja'])
            for key, item in value.items():
                if key != 'furigana': visit(item)
            if value.get('kind') == 'vocab':
                source = value.get('source', {})
                word, reading = source.get('word', ''), hiragana(source.get('reading', ''))
                level = value.get('level', source.get('level'))
                # The actual flashcard's authored reading disambiguates homographs.
                if KANJI.search(word):
                    if should_show(course_level, level) and KANA_READING.fullmatch(reading):
                        annotations[word] = ruby_parts(word, reading, level)
                    else:
                        annotations[word] = [{'text': word}]
        elif isinstance(value, (list, tuple)):
            for item in value: visit(item)
    visit(payload)
    # Readings are useful while studying, but disclose the answer in a reading
    # question. Exact plain annotations also prevent partial-word UI fallback.
    for sentence in reading_questions:
        annotations[sentence] = [{'text': sentence}]
    return {**payload, 'furigana': {'course_level': course_level, 'texts': annotations}}
