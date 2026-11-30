"""Replace unrestricted source sentences with authored Unit 2 beginner practice.

Old exercises and attempts remain immutable. One-to-one aliases carry scores
forward, while unanswered questions and future retries use the new revision.
"""
from copy import deepcopy
from datetime import datetime
import hashlib
import json
from pathlib import Path
from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise
from ..services.curriculum_service import exercises

UNIT = 'n5-25-u002'
RELEASE = 'n5-unit2-beginner-v1'
MEANINGS = {
    '本':'quyển sách', 'ノート':'quyển vở', '万年筆':'bút máy', 'かばん':'cặp; túi xách',
    '物':'đồ vật', 'ボールペン':'bút bi', 'ペン':'bút (nói chung)', 'ここ':'ở đây',
    '忘れる':'quên', 'ズボン':'quần dài', '上手':'giỏi; khéo léo', 'みんな':'mọi người',
    '開ける':'mở (một vật)', 'ナイフ':'con dao', 'セーター':'áo len', '青い':'màu xanh dương',
    '昼':'buổi trưa', '家庭':'gia đình; hộ gia đình', '花瓶':'bình hoa', 'おいしい':'ngon',
    '辞書':'từ điển', '五つ':'năm cái', 'すぐに':'ngay lập tức', '頭':'đầu (bộ phận cơ thể)',
    'すぐ':'ngay; ngay lập tức', '覚える':'ghi nhớ', '吸う':'hít; hút', '春':'mùa xuân',
}
OBJECTS = {'本','ノート','万年筆','かばん','物','ボールペン','ペン','ズボン','ナイフ','セーター','花瓶','辞書','頭'}
VERBS = {'忘れる','開ける','覚える','吸う'}
GRAMMAR = {
    'grammar:no': ('これは私（　）本です。','の','Nối người sở hữu với đồ vật bằng の.',
        'Người sở hữu + の + đồ vật', 'これは私の本です。','Đây là sách của tôi.'),
    'grammar:kore-sore-are-dore': ('（　）は私の本です。','これ','これ đứng độc lập để chỉ đồ vật ở gần người nói.',
        'これ / それ / あれ + は + danh từ + です', 'これは本です。','Đây là sách.'),
    'grammar:kono-sono-ano-dono': ('（　）本は私のです。','この','この đứng ngay trước danh từ 本.',
        'この / その / あの + danh từ', 'この本は私のです。','Quyển sách này là của tôi.'),
    'grammar:to-iu-named': ('田中（　）名前です。','という','AというB: B có tên là A. Không cần dùng thể て trong câu này.',
        'Tên gọi + という + danh từ', '田中という名前です。','Đó là tên Tanaka.'),
}
GRAMMAR_CHOICES = {
    'grammar:no':['の','は','か','です'],
    'grammar:kore-sore-are-dore':['これ','この','その','どの'],
    'grammar:kono-sono-ano-dono':['この','これ','ここ','どれ'],
    'grammar:to-iu-named':['という','これ','その','あれ'],
}


def repair(db, export_path=None):
    unit = db.get(CurriculumUnit,UNIT)
    if not unit: raise ValueError('Import the 25-unit N5 curriculum first')
    if unit.content.get('beginner_repair_id') == RELEASE:
        return {'release_id':RELEASE,'already_applied':True}
    items = {i.id:i for i in db.query(CurriculumItem).filter_by(unit_id=UNIT)}
    vocab = [items[key] for key in unit.content['vocab_ids']]
    if {i.content['source']['word'] for i in vocab} != set(MEANINGS):
        raise ValueError('Unexpected Unit 2 vocabulary; review this migration')
    old = [q for stage in ['vocab_test','grammar_test','integration'] for q in exercises(db,UNIT,stage)]
    prepared, replacements = [], {}
    for index, row in enumerate(old):
        c = deepcopy(row.content)
        if row.stage == 'vocab_test':
            item = items[c['target_item_ids'][0]].content
            word = item['source']['word']
            excluded = {'すぐ','すぐに'} if word in {'すぐ','すぐに'} else {'ペン','ボールペン','万年筆'} if word in {'ペン','ボールペン','万年筆'} else {word}
            pool = [w for w in MEANINGS if w not in excluded]
            if word in VERBS: pool = [w for w in pool if w in VERBS]
            choices = [word] + pool[:3]
            offset = index%4
            choices = choices[offset:]+choices[:offset]
            c.update(type='multiple_choice_cloze', options=[{'id':k,'text':w} for k,w in zip('abcd',choices)],
                accepted_answers=['abcd'[choices.index(word)]],
                prompt=f'Gợi ý nghĩa: “{MEANINGS[word]}”. Chọn từ phù hợp với chỗ trống.',
                sentence_ja='これは（　）です。' if word in OBJECTS else 'ことば：（　）',
                jlpt_item_type='contextual_vocabulary' if word in OBJECTS else 'vocabulary_meaning',
                explanation_vi=f"{word}（{item['source']['reading']}）: {MEANINGS[word]}. " +
                    ('Câu mẫu chỉ dùng これ và です.' if word in OBJECTS else 'Câu này chỉ kiểm tra nghĩa của từ, chưa yêu cầu chia động từ hay dùng mẫu câu mới.'),
                required_grammar_ids=['grammar:kore-sore-are-dore','grammar:desu'] if word in OBJECTS else [])
            for key in ['source_example','translation_vi','prefix','suffix','star_index']:
                c.pop(key,None)
        elif c['type'] != 'star_order':
            target = c['target_item_ids'][0]
            sentence, answer, explanation, _, _, meaning = GRAMMAR[target]
            choices=GRAMMAR_CHOICES[target]
            offset=index%4
            choices=choices[offset:]+choices[:offset]
            options=[{'id':k,'text':w} for k,w in zip('abcd',choices)]
            key = next(o['id'] for o in options if o['text']==answer)
            c.update(sentence_ja=sentence, prompt=f'Điền từ để có nghĩa: “{meaning}”.',options=options,
                accepted_answers=[key],explanation_vi=explanation,required_grammar_ids=[target,'grammar:desu'])
            c.pop('translation_vi',None)
        else:
            c['required_grammar_ids']=['grammar:no','grammar:desu','grammar:kore-sore-are-dore']
        for key in ['exercise_id','source_draft_ids','generation_run_id','editorial_release_id']:
            c.pop(key,None)
        c.update(content_release=RELEASE,review_status='assistant_authored_beginner_repair_requires_review',
            lesson_priority=index,source_exercise_id=row.id,official_exam=False)
        key = 'beginner-u002:'+hashlib.sha256(json.dumps(c,ensure_ascii=False,sort_keys=True).encode()).hexdigest()[:48]
        c['exercise_id']=key
        prepared.append((row.stage,c))
        replacements[row.id]=key
    for stage,c in prepared:
        db.add(CurriculumExercise(id=c['exercise_id'],unit_id=UNIT,stage=stage,content=c))
    item_updates=[]
    for item in vocab:
        c=deepcopy(item.content)
        word=c['source']['word']
        if c.get('vocabulary_note'):
            note=c['vocabulary_note']
            example = 'これは'+word+'です。' if word in OBJECTS else word
            note['example']={'ja':example,'vi':'Đây là '+MEANINGS[word]+'.' if word in OBJECTS else MEANINGS[word],
                'source':'authored_unit2_beginner_example'}
            if word in VERBS:
                note['usage_vi']='Ở bài này nhận diện nghĩa và cách đọc của động từ. Cách chia và dùng trong câu sẽ học ở bài sau.'
            c['beginner_repair_id']=RELEASE
            item.content=c
            item_updates.append(c)
    for target,values in GRAMMAR.items():
        c=deepcopy(items[target].content)
        _,_,explanation,formation,example,meaning=values
        c['lesson']={'meaning_vi':explanation,'formation_vi':formation,'tip_vi':'Chỉ dùng mẫu câu trong Unit 1–2.',
            'examples':[{'ja':example,'vi':meaning}]}
        c['beginner_repair_id']=RELEASE
        items[target].content=c
        item_updates.append(c)
    content=deepcopy(unit.content)
    old_ids=set(replacements)
    content['active_exercise_ids']=[key for key in content.get('active_exercise_ids',[]) if key not in old_ids]+list(replacements.values())
    content['exercise_replacements']={**content.get('exercise_replacements',{}),**replacements}
    content['beginner_repair_id']=RELEASE
    unit.content=content
    db.commit()
    release={'release_id':RELEASE,'unit_id':UNIT,'official_exam':False,
        'review_status':'assistant_authored_requires_teacher_review','exercise_replacements':replacements,
        'questions':[c for _,c in prepared],'items':item_updates}
    if export_path:
        Path(export_path).write_text(json.dumps(release,ensure_ascii=False,indent=2),encoding='utf-8')
    return {'release_id':RELEASE,'questions':len(prepared),'items':len(item_updates),'history_preserved':True}


if __name__=='__main__':
    with Session(engine) as db:
        unit=db.get(CurriculumUnit,UNIT)
        if unit and unit.content.get('beginner_repair_id')!=RELEASE:
            path=Path('backups') / f'unit2-before-beginner-{datetime.now():%Y%m%d-%H%M%S}.json'
            path.parent.mkdir(exist_ok=True)
            path.write_text(json.dumps({'unit':unit.content,'items':[i.content for i in db.query(CurriculumItem).filter_by(unit_id=UNIT)]},ensure_ascii=False,indent=2),encoding='utf-8')
        print(repair(db,Path(__file__).resolve().parents[1]/'data/n5_unit2_beginner.private.json'))
