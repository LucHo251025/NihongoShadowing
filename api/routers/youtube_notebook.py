from hashlib import sha256
from typing import Annotated
from unicodedata import normalize

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import BaseModel, Field, StringConstraints
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models.youtube_notebook import YoutubeNotebookEntry
from ..services.furigana import tokenizer
from ..services.youtube_identity import require_youtube_account


router = APIRouter(prefix="/youtube/notebook", tags=["YouTube Shadowing"])
Entry = YoutubeNotebookEntry
Account = Annotated[str, Depends(require_youtube_account)]
Database = Annotated[Session, Depends(get_db)]
Sentence = Annotated[str, StringConstraints(min_length=1, max_length=2000)]
Word = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
PAGE_SIZE = 30


class WordRequest(BaseModel):
    sentence: Sentence


class SubtitleWord(BaseModel):
    text: str
    lookup: str | None = None


class NotebookDraft(WordRequest):
    word: Word
    reading: Annotated[str, StringConstraints(strip_whitespace=True, max_length=120)] = ""
    meaning: Sentence
    translation: str = Field(default="", max_length=2000)
    video_id: str = Field(pattern=r"^[A-Za-z0-9_-]{11}$")
    start_ms: int = Field(ge=0, le=2_147_483_647)


class NotebookItem(NotebookDraft):
    id: int


class NotebookPage(BaseModel):
    entries: list[NotebookItem]
    next_before: int | None


@router.post("/words")
def split_subtitle(request: WordRequest) -> list[SubtitleWord]:
    words = []
    offset = 0
    for token in tokenizer().tokenize(request.sentence):
        text = token.surface
        start = request.sentence.find(text, offset)
        if start < 0:
            return [SubtitleWord(text=request.sentence)]
        if start > offset:
            words.append(SubtitleWord(text=request.sentence[offset:start]))
        lookup = text if token.base_form == "*" else token.base_form
        if token.part_of_speech.startswith("記号") or not any(c.isalpha() for c in text):
            lookup = None
        words.append(SubtitleWord(text=text, lookup=lookup))
        offset = start + len(text)
    if offset < len(request.sentence):
        words.append(SubtitleWord(text=request.sentence[offset:]))
    return words


@router.get("")
def list_words(account: Account, db: Database, before: Annotated[int | None, Query(gt=0)] = None) -> NotebookPage:
    query = select(Entry).where(Entry.account == account)
    if before is not None:
        query = query.where(Entry.id < before)
    rows = list(db.scalars(query.order_by(Entry.id.desc()).limit(PAGE_SIZE + 1)))
    return NotebookPage(
        entries=[NotebookItem(id=row.id, **row.payload) for row in rows[:PAGE_SIZE]],
        next_before=rows[PAGE_SIZE - 1].id if len(rows) > PAGE_SIZE else None,
    )


@router.post("", status_code=201)
def save_word(draft: NotebookDraft, account: Account, db: Database) -> NotebookItem:
    word_key = sha256(normalize("NFKC", draft.word).casefold().encode()).hexdigest()
    entry = Entry(account=account, word_key=word_key, payload=draft.model_dump())
    db.add(entry)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        duplicate = db.scalar(select(Entry.id).where(Entry.account == account, Entry.word_key == word_key))
        if duplicate is not None:
            raise HTTPException(409, "Từ này đã có trong sổ tay.")
        raise
    return NotebookItem(id=entry.id, **entry.payload)


@router.delete("/{entry_id}", status_code=204)
def remove_word(entry_id: int, account: Account, db: Database) -> Response:
    result = db.execute(delete(Entry).where(Entry.account == account, Entry.id == entry_id))
    if result.rowcount == 0:
        raise HTTPException(404, "Không tìm thấy từ đã lưu.")
    db.commit()
    return Response(status_code=204)
