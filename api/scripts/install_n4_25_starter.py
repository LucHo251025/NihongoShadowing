"""Install 19 short N4 starter units after the six existing lessons.

These are assistant-authored pilot materials, not a complete JLPT syllabus.
Existing units, learner history, and pending model output are preserved.
"""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise
from ..services.n4_artifacts import read_n4_text

DATA=Path(__file__).resolve().parents[1]/'data'
PREFIX='n4-starter25-u'


def build():
    seeds=json.loads(read_n4_text(DATA/'n4_25_grammar_kaiwa_seeds.json'))
    extra=json.loads(read_n4_text(DATA/'n4_25_grammar_extra.json'))
    chats=json.loads(read_n4_text(DATA/'n4_25_kaiwa_extra.json'))
    notes=json.loads(read_n4_text(DATA/'n4_25_editorial_notes.json'))
    words=json.loads(read_n4_text(DATA/'n4_25_context_vocab.json'))
    if not all(len(x)==25 for x in (seeds,extra,chats,notes,words)):
        raise ValueError('Expected 25 source groups')
    pool=[w for group in words for w in group]
    units=[];items=[];exercises=[]
    for i in range(6,25):
        num=i+1; uid=f'{PREFIX}{num:03}'; seed=seeds[i]; supplementary=extra[i]; note=notes[i]
        vocab_ids=[]; active=[]
        def question(tag,stage,target,sentence,choices,answer,prompt,explanation,translation=None):
            if len(choices)!=4 or len(set(choices))!=4 or not 0<=answer<4:
                raise ValueError('Invalid choices '+uid+tag)
            shift=int(hashlib.sha256((uid+tag).encode()).hexdigest()[:2],16)%4
            order=list(range(4))[shift:]+list(range(4))[:shift]
            eid=f'{uid}:{tag}'
            content=dict(exercise_id=eid,unit_id=uid,stage=stage,type='multiple_choice_cloze',
                         prompt=prompt,sentence_ja=sentence,options=[dict(id=chr(97+j),text=choices[k]) for j,k in enumerate(order)],
                         accepted_answers=[chr(97+order.index(answer))],explanation_vi=explanation,
                         target_item_ids=[target],review_status='assistant_authored_requires_teacher_review',
                         provenance='assistant_authored_pilot',official_exam=False,answer_visibility='server_only')
            if translation: content['translation_vi']=translation
            active.append(eid);exercises.append((eid,uid,stage,content))
        for j,(word,reading,meaning) in enumerate(words[i]):
            key=f'vocab:{uid}:{j}';vocab_ids.append(key)
            item=dict(item_id=key,unit_id=uid,kind='vocab',level='N4',meaning_language='vi',translation_vi=meaning,
                      source=dict(word=word,reading=reading,romaji='',meanings=[meaning],examples=[]),
                      vocabulary_note=dict(word=word,reading=reading,romaji='',meaning_vi=meaning,usage_vi=meaning),
                      review_status='assistant_authored_requires_teacher_review')
            items.append((key,uid,item))
            distractors=[]
            for candidate in pool:
                if candidate[2]!=meaning and candidate[2] not in distractors: distractors.append(candidate[2])
                if len(distractors)==3: break
            question(f'vocab-{j}','vocab_test',key,f'「{word}」',[meaning,*distractors],0,
                     'Chọn nghĩa tiếng Việt của từ.',f'「{word}」 đọc là {reading}, nghĩa là {meaning}.')
        grammar_id=f'grammar:{uid}:0'
        g=dict(item_id=grammar_id,unit_id=uid,kind='grammar',level='N4',source_item_id=seed['grammar_id'],
               source=dict(id=seed['grammar_id'].split(':',1)[-1],pattern=note['formation'],meaning=seed['explanation'],examples=[]),
               explanation_vi=seed['explanation'],lesson=dict(meaning_vi=seed['explanation'],formation_vi=note['formation'],tip_vi=note['tip'],
               examples=[dict(ja=seed['sentence'].replace('（　）',seed['options'][seed['answer']]),vi=seed['vi'])]),
               review_status='assistant_authored_requires_teacher_review')
        items.append((grammar_id,uid,g))
        for j,row in enumerate((seed,supplementary)):
            question(f'grammar-{j}','grammar_test',grammar_id,row['sentence'],row['options'],row.get('answer',0),
                     'Chọn cách diễn đạt phù hợp với nghĩa câu.',seed['explanation'],row['vi'])
        # One application item is required by the existing lesson state machine.
        question('integration','integration',grammar_id,supplementary['sentence'],supplementary['options'],0,
                 'Vận dụng mẫu câu đã học.',seed['explanation'],supplementary['vi'])
        cards=[]
        for row in (dict(question=seed['question'],question_vi=seed['question_vi'],reply=seed['reply'],reply_vi=seed['reply_vi']),chats[i]):
            cards.append(dict(item_id=vocab_ids[0],question_ja=row['question'],question_vi=row['question_vi'],
                              cue_vi='Trả lời bằng tiếng Nhật.',model_ja=row['reply'],model_vi=row['reply_vi']))
        prev='n4-kaiwa-u006' if num==7 else f'{PREFIX}{num-1:03}'
        content=dict(unit_id=uid,level='N4',sequence=num,title_vi=note['goal'].rstrip('.'),title_ja='日本語の練習',
                     objective_vi=note['goal'],status='published_editorial',lesson_kind='thematic',
                     prerequisite_unit_ids=[prev],vocab_ids=vocab_ids,grammar_ids=[grammar_id],kanji_ids=[],
                     integration_target_ids=[grammar_id],active_exercise_ids=active,
                     stage_order=['flashcards','vocab_test','grammar_lesson','grammar_test','integration'],
                     speaking_practice=dict(objective_vi=note['goal'],cards=cards),
                     shadowing=dict(status='deferred',script=[],audio_path=None),
                     course_scope='short_starter_not_full_n4',
                     review_status='assistant_authored_requires_teacher_review',
                     attribution='Assistant-authored exercises; grammar target identifiers from OpenJLPT CC-BY-SA-4.0')
        units.append((uid,content))
    return units,items,exercises


def install(db,dry_run=False):
    for i in range(1,7):
        unit=db.get(CurriculumUnit,f'n4-kaiwa-u{i:03}')
        if not unit or unit.content.get('status')!='published_editorial':
            raise ValueError('Existing six N4 lessons are required')
    units,items,exercises=build()
    prepared=[(CurriculumUnit,k,c,{}) for k,c in units]
    prepared += [(CurriculumItem,k,c,{'unit_id':u}) for k,u,c in items]
    prepared += [(CurriculumExercise,k,c,{'unit_id':u,'stage':s}) for k,u,s,c in exercises]
    new=[]
    for cls,key,content,fields in prepared:
        old=db.get(cls,key)
        if old and (old.content!=content or any(getattr(old,k)!=v for k,v in fields.items())):
            raise ValueError('Existing content differs: '+key)
        if old is None: new.append((cls,key,content,fields))
    if not dry_run:
        for cls,key,content,fields in new:
            if cls is CurriculumItem and not db.get(CurriculumUnit,fields['unit_id']): db.flush()
            db.add(cls(id=key,content=content,**fields))
        db.commit()
    return {'existing_lessons':6,'new_lessons':len(units),'new_items':len(items),'new_exercises':len(exercises),
            'would_insert':len(new),'dry_run':dry_run,'scope':'short_assistant_authored_pilot_requires_teacher_review'}


if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser();parser.add_argument('--apply',action='store_true');args=parser.parse_args()
    if engine.url.database!='nihongo_demo' or engine.url.host not in ('localhost','127.0.0.1','::1'):
        raise ValueError('Local nihongo_demo database required')
    with Session(engine) as db: print(json.dumps(install(db,dry_run=not args.apply)))
