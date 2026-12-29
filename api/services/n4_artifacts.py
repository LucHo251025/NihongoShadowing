"""Read archived N4 authoring artifacts from MySQL, with file fallback for tests."""
import hashlib
from pathlib import Path
from sqlalchemy import text
from ..database import engine

DATA=Path(__file__).resolve().parents[1]/'data'


def read_n4_text(path):
    path=Path(path)
    key=path.resolve().relative_to(DATA.resolve()).as_posix()
    if path.exists():
        return path.read_text(encoding='utf-8')
    with engine.connect() as conn:
        row=conn.execute(text('SELECT contents, sha256 FROM n4_authoring_artifacts WHERE path=:path'),{'path':key}).first()
    if not row:
        raise FileNotFoundError(key)
    content=bytes(row.contents)
    if hashlib.sha256(content).hexdigest()!=row.sha256:
        raise ValueError('N4 artifact checksum mismatch: '+key)
    return content.decode('utf-8')
