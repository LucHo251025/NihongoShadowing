"""Apply local vocabulary notes without changing questions, grading or history."""
import argparse
from copy import deepcopy
import json
from pathlib import Path
from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumItem,CurriculumUnit

DEFAULT=Path(__file__).resolve().parents[1]/'data/n5_vocabulary_vi.json'


def localize(db,path=DEFAULT):
    data=json.loads(Path(path).read_text(encoding='utf-8'))
    profiles=data['items']
    ids={key for u in db.query(CurriculumUnit)
         if u.content.get('level')=='N5' and u.content.get('lesson_kind')!='kana_foundation' and not u.content.get('status','').startswith('archived_')
         for key in u.content['vocab_ids']}
    if ids != set(profiles):raise ValueError('Localization must cover exactly the active N5 vocabulary')
    prepared=[]
    for key in sorted(ids):
        item=db.get(CurriculumItem,key);p=profiles[key];s=item.content['source']
        if p['word']!=s['word'] or p['reading']!=s['reading']:
            raise ValueError('Vocabulary identity mismatch')
        if not all(isinstance(p.get(k),str) and p[k].strip() for k in ['meaning_vi','usage_vi','romaji']):
            raise ValueError('Missing Vietnamese notes or pronunciation')
        c=deepcopy(item.content)
        c.update(translation_vi=p['meaning_vi'],meaning_language='vi',
                 translation_status=p['translation_status'],vocabulary_note=p)
        if c!=item.content:prepared.append((item,c))
    for item,c in prepared:item.content=c
    db.commit()
    return {'vocabulary_items':len(ids),'updated':len(prepared),'history_changed':False}


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--data',type=Path,default=DEFAULT)
    args=parser.parse_args()
    with Session(engine) as db:print(json.dumps(localize(db,args.data)))
