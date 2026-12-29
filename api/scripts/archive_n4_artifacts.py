"""Move local N4-25 authoring artifacts into local MySQL after verification."""
import hashlib
from pathlib import Path
from sqlalchemy import text
from ..database import engine

DATA=Path(__file__).resolve().parents[1]/'data'
ROOT_FILES=('n4_25_context_vocab.json','n4_25_editorial_notes.json','n4_25_grammar_extra.json',
            'n4_25_grammar_kaiwa_seeds.json','n4_25_kaiwa_extra.json','n4_25_vocabulary_vi_drafts.json')
FOLDERS=('n4_25_grammar_kaiwa_drafts','n4_25_lesson_drafts','n4_25_training_drafts')


def archive(delete_local=False):
    if engine.url.database!='nihongo_demo' or engine.url.host not in ('localhost','127.0.0.1','::1'):
        raise ValueError('Local nihongo_demo MySQL required')
    root=DATA.resolve()
    paths=[root/name for name in ROOT_FILES if (root/name).is_file()]
    for folder in FOLDERS:
        directory=(root/folder).resolve()
        if directory.parent!=root: raise ValueError('Invalid N4 folder')
        if directory.is_dir():
            paths.extend(p for p in directory.iterdir() if p.is_file() and p.suffix in ('.json','.jsonl','.csv'))
    entries=[]
    for path in paths:
        resolved=path.resolve()
        if not resolved.is_relative_to(root): raise ValueError('Artifact outside data root')
        content=resolved.read_bytes()
        entries.append((resolved,resolved.relative_to(root).as_posix(),content,hashlib.sha256(content).hexdigest()))
    with engine.begin() as conn:
        conn.execute(text('CREATE TABLE IF NOT EXISTS n4_authoring_artifacts (path VARCHAR(255) PRIMARY KEY, contents LONGBLOB NOT NULL, sha256 CHAR(64) NOT NULL)'))
        for _,key,content,digest in entries:
            existing=conn.execute(text('SELECT sha256 FROM n4_authoring_artifacts WHERE path=:path'),{'path':key}).first()
            if existing and existing.sha256!=digest:
                raise ValueError('Refusing to overwrite a different stored version: '+key)
            if not existing:
                conn.execute(text('INSERT INTO n4_authoring_artifacts(path,contents,sha256) VALUES(:path,:contents,:sha256)'),
                             {'path':key,'contents':content,'sha256':digest})
    with engine.connect() as conn:
        for _,key,content,digest in entries:
            row=conn.execute(text('SELECT contents,sha256 FROM n4_authoring_artifacts WHERE path=:path'),{'path':key}).one()
            if row.sha256!=digest or hashlib.sha256(bytes(row.contents)).hexdigest()!=digest:
                raise ValueError('Database verification failed: '+key)
    if delete_local:
        for path,key,content,digest in entries:
            if hashlib.sha256(path.read_bytes()).hexdigest()!=digest:
                raise ValueError('File changed after archive: '+key)
        for path,_,_,_ in entries: path.unlink()
    return {'verified_in_mysql':len(entries),'local_deleted':len(entries) if delete_local else 0}


if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser();parser.add_argument('--delete-local',action='store_true');args=parser.parse_args()
    print(archive(delete_local=args.delete_local))
