"""Publish explicit editorial revisions while retaining raw drafts and learner history."""
import argparse
from collections import Counter
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re

from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumExercise, CurriculumGenerationRun, CurriculumItem, CurriculumUnit
from .import_generated_questions import question_payload

DEFAULT = Path(__file__).resolve().parents[1] / 'data/n5_editorial_questions.private.json'
STAGES = {'contextual_vocabulary':'vocab_test', 'sentential_grammar':'grammar_test',
          'sentence_composition':'integration'}


def digest(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,ensure_ascii=False).encode()).hexdigest()


def publish(db, path=DEFAULT, *, dry_run=False):
    release = json.loads(Path(path).read_text(encoding='utf-8'))
    if (release.get('schema_version') != 1 or release.get('official_exam') is not False
            or release.get('review_source') != 'assistant_editorial_review'):
        raise ValueError('Explicit editorial release metadata required')
    run_id = release['source_generation_run_id']
    if not db.get(CurriculumGenerationRun,run_id):
        raise ValueError('Source model run must be imported first')
    release_id = 'n5-edited-' + digest(release)[:20]
    units = {key:db.get(CurriculumUnit,key) for key in release['unit_ids']}
    if len(units) != len(release['unit_ids']) or not units:
        raise ValueError('Unique target units required')
    for unit in units.values():
        if not unit or unit.content.get('level') != 'N5' or unit.content.get('status','').startswith('archived_'):
            raise ValueError('Unknown or archived N5 unit')
    drafts = {}
    for row in db.query(CurriculumExercise).filter_by(stage='generated_draft'):
        c=row.content
        if c.get('generation_run_id') == run_id:
            key=(row.unit_id,c['jlpt_item_type'])
            drafts.setdefault(key,[]).append(row)
    prepared, seen = [], set()
    for entry in release['entries']:
        uid, kind, q = entry['unit_id'],entry['jlpt_item_type'],entry['question']
        key=(uid,kind)
        if uid not in units or kind not in STAGES or key in seen:
            raise ValueError('Exactly one question of each type per unit is required')
        seen.add(key)
        target_ids=entry['target_item_ids']
        if not target_ids or len(set(target_ids)) != len(target_ids):
            raise ValueError('Unique content targets required')
        for target in target_ids:
            item=db.get(CurriculumItem,target)
            if not item or item.unit_id != uid or not target.startswith('vocab:' if kind=='contextual_vocabulary' else 'grammar:'):
                raise ValueError('Question targets the wrong learning content')
        source_ids=[]
        if entry['provenance']=='editor_corrected_model_output':
            source=drafts.get(key,[])
            if (len(source)!=1 or digest(question_payload(source[0].content))!=entry.get('source_question_sha256')
                    or source[0].content['target_item_ids']!=target_ids):
                raise ValueError('Editorial revision does not match its raw source')
            source_ids=[source[0].id]
        elif entry['provenance']!='editor_authored_supplement' or drafts.get(key):
            raise ValueError('Supplement must fill a genuinely missing model output')
        options=q.get('options',[])
        if (not isinstance(options,list) or len(options)!=4 or not all(isinstance(o,dict) for o in options)
                or {o.get('id') for o in options}!=set('abcd')
                or not all(isinstance(o.get('text'),str) and o['text'].strip() for o in options)
                or len({o['text'] for o in options})!=4
                or any(re.search(r'[（(][A-Za-z]',o['text']) for o in options)):
            raise ValueError('Four distinct choices without source metadata labels required')
        if not all(isinstance(q.get(k),str) and q[k].strip() for k in ['prompt_vi','explanation_vi']):
            raise ValueError('Question and explanation are required')
        c={'unit_id':uid,'target_item_ids':target_ids,'type':q['type'],'prompt':q['prompt_vi'],
           'options':deepcopy(options),'explanation_vi':q['explanation_vi'],'jlpt_item_type':kind,
           'review_status':'editor_reviewed','review_source':release['review_source'],
           'provenance':entry['provenance'],'source_draft_ids':source_ids,'generation_run_id':run_id,
           'editorial_release_id':release_id,'official_exam':False,'answer_visibility':'server_only',
           'lesson_priority':0}
        if kind=='sentence_composition':
            order=q.get('correct_order')
            if (q['type']!='star_order' or not isinstance(order,list) or len(order)!=4 or set(order)!=set('abcd')
                    or type(q.get('star_index')) is not int or q['star_index'] not in range(4)
                    or not all(isinstance(q.get(k),str) for k in ['prefix','suffix'])):
                raise ValueError('Invalid star-order question')
            c.update(prefix=q['prefix'],suffix=q['suffix'],star_index=q['star_index'],accepted_answers=[json.dumps(order)])
        else:
            if q['type']!='multiple_choice_cloze' or q.get('answer_id') not in set('abcd') or q.get('sentence_ja','').count('（　）')!=1:
                raise ValueError('Invalid cloze question')
            c.update(sentence_ja=q['sentence_ja'],accepted_answers=[q['answer_id']])
        exercise_id='reviewed:'+digest(c)[:48]
        c['exercise_id']=exercise_id
        existing=db.get(CurriculumExercise,exercise_id)
        if existing and (existing.content!=c or existing.stage!=STAGES[kind]):
            raise ValueError('Existing editorial question differs')
        prepared.append((uid,exercise_id,STAGES[kind],c,existing))
    if seen!={(uid,kind) for uid in units for kind in STAGES}:
        raise ValueError('Incomplete per-unit question set')
    receipt={'release_id':release_id,'units':len(units),'questions':len(prepared),
             'inserted':sum(row[4] is None for row in prepared),
             'stages':dict(Counter(row[2] for row in prepared)),
             'provenance':dict(Counter(row[3]['provenance'] for row in prepared)),
             'dry_run':dry_run,'exercise_ids':[row[1] for row in prepared]}
    if dry_run:
        return receipt
    for uid,exercise_id,stage,c,existing in prepared:
        if not existing:
            db.add(CurriculumExercise(id=exercise_id,unit_id=uid,stage=stage,content=c))
    for uid,unit in units.items():
        content=deepcopy(unit.content)
        active=content.get('active_exercise_ids')
        if active is None:
            active=[e.id for e in db.query(CurriculumExercise).filter_by(unit_id=uid) if e.stage in STAGES.values()]
        content['active_exercise_ids']=list(dict.fromkeys(active+[row[1] for row in prepared if row[0]==uid]))
        content['editorial_release_ids']=list(dict.fromkeys(content.get('editorial_release_ids',[])+[release_id]))
        if content!=unit.content:
            unit.content=content
    db.commit()
    return receipt


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--release',type=Path,default=DEFAULT)
    parser.add_argument('--dry-run',action='store_true')
    parser.add_argument('--receipt',type=Path)
    args=parser.parse_args()
    with Session(engine) as db:
        result=publish(db,args.release,dry_run=args.dry_run)
        if args.receipt:
            args.receipt.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
        print(json.dumps({k:v for k,v in result.items() if k!='exercise_ids'},ensure_ascii=False))
