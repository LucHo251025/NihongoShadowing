"""Create editorial grammar and guided-dialogue seeds for each N4 unit."""
from collections import Counter
import csv
import hashlib
import json
from pathlib import Path
from ..services.n4_artifacts import read_n4_text

DATA = Path(__file__).resolve().parents[1] / 'data'
OUT = DATA/'n4_25_grammar_kaiwa_drafts'


def build(output=OUT):
    outline = json.loads(read_n4_text(DATA/'n4_25_training_drafts/unit_outline.json'))
    seeds = json.loads(read_n4_text(DATA/'n4_25_grammar_kaiwa_seeds.json'))
    grammar_extra = json.loads(read_n4_text(DATA/'n4_25_grammar_extra.json'))
    kaiwa_extra = json.loads(read_n4_text(DATA/'n4_25_kaiwa_extra.json'))
    if any(len(group) != 25 for group in (outline,seeds,grammar_extra,kaiwa_extra)):
        raise ValueError('Expected exactly 25 units and seeds')
    splits={'train':[],'validation':[],'test':[]}
    for unit, seed, extra_grammar, extra_kaiwa in zip(outline,seeds,grammar_extra,kaiwa_extra):
        if seed['grammar_id'] not in unit['grammar_ids']:
            raise ValueError(f"Grammar target does not belong to {unit['unit_id']}")
        if len(seed['options']) != 4 or len(set(seed['options'])) != 4 or seed['sentence'].count('（　）') != 1:
            raise ValueError('Invalid grammar question')
        for field in ('vi','explanation','question','question_vi','reply','reply_vi'):
            if not isinstance(seed.get(field),str) or not seed[field].strip():
                raise ValueError('Missing seed field: '+field)
        if seed['answer'] not in range(4):
            raise ValueError('Invalid answer')
        split=unit['split']; uid=unit['unit_id']; target=seed['grammar_id']
        shift=int(hashlib.sha256(uid.encode()).hexdigest()[:2],16)%4
        order=list(range(4))[shift:]+list(range(4))[:shift]
        opts=[{'id':chr(97+i),'text':seed['options'][o]} for i,o in enumerate(order)]
        grammar_request={'task':'sentential_grammar','level':'N4','unit_id':uid,'target':target,
                         'instruction_vi':'Tạo câu hỏi ngữ pháp có bốn lựa chọn và lời giải tiếng Việt.'}
        grammar_answer={'type':'multiple_choice_cloze','sentence_ja':seed['sentence'],'translation_vi':seed['vi'],
                        'options':opts,'answer_id':chr(97+order.index(seed['answer'])),
                        'explanation_vi':seed['explanation'],'review_required':True}
        kaiwa_request={'task':'guided_kaiwa','level':'N4','unit_id':uid,'target':target,
                       'question_ja':seed['question'],'question_vi':seed['question_vi'],
                       'instruction_vi':'Tạo một câu trả lời mẫu tự nhiên và bản dịch tiếng Việt.'}
        kaiwa_answer={'model_ja':seed['reply'],'model_vi':seed['reply_vi'],'review_required':True}
        for task,request,answer in [('sentential_grammar',grammar_request,grammar_answer),('guided_kaiwa',kaiwa_request,kaiwa_answer)]:
            splits[split].append({'task':task,'level':'N4','unit_id':uid,'source_item_ids':[target],
                'quality':'assistant_authored_requires_teacher_review','messages':[
                    {'role':'system','content':'Biên soạn bài luyện tiếng Nhật N4; trả JSON và đánh dấu cần được giáo viên kiểm tra.'},
                    {'role':'user','content':json.dumps(request,ensure_ascii=False)},
                    {'role':'assistant','content':json.dumps(answer,ensure_ascii=False)}]})
        if extra_grammar['sentence'].count('（　）') != 1 or len(extra_grammar['options']) != 4 or len(set(extra_grammar['options'])) != 4:
            raise ValueError('Invalid additional grammar question')
        extra_order=list(range(4))[((shift+1)%4):]+list(range(4))[:((shift+1)%4)]
        extra_answer={'type':'multiple_choice_cloze','sentence_ja':extra_grammar['sentence'],
                      'translation_vi':extra_grammar['vi'],
                      'options':[{'id':chr(97+i),'text':extra_grammar['options'][o]} for i,o in enumerate(extra_order)],
                      'answer_id':chr(97+extra_order.index(0)), 'explanation_vi':seed['explanation'], 'review_required':True}
        extra_request={**grammar_request,'variation':2}
        extra_kaiwa_request={**kaiwa_request,'question_ja':extra_kaiwa['question'],
                             'question_vi':extra_kaiwa['question_vi'],'variation':2}
        extra_kaiwa_answer={'model_ja':extra_kaiwa['reply'],'model_vi':extra_kaiwa['reply_vi'],'review_required':True}
        for task,request,answer in [('sentential_grammar',extra_request,extra_answer),('guided_kaiwa',extra_kaiwa_request,extra_kaiwa_answer)]:
            splits[split].append({'task':task,'level':'N4','unit_id':uid,'source_item_ids':[target],
                'quality':'assistant_authored_requires_teacher_review','messages':[
                    {'role':'system','content':'Biên soạn bài luyện tiếng Nhật N4; trả JSON và đánh dấu cần được giáo viên kiểm tra.'},
                    {'role':'user','content':json.dumps(request,ensure_ascii=False)},
                    {'role':'assistant','content':json.dumps(answer,ensure_ascii=False)}]})
    output=Path(output); output.mkdir(parents=True,exist_ok=True)
    digest=hashlib.sha256()
    for split,rows in splits.items():
        payload=''.join(json.dumps(r,ensure_ascii=False)+'\n' for r in rows).encode('utf-8')
        (output/f'{split}.jsonl').write_bytes(payload)
        digest.update(split.encode());digest.update(payload)
    with (output/'review_worklist.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.DictWriter(f,fieldnames=['unit_id','grammar_id','sentence_ja','translation_vi','choices',
                                           'answer','explanation_vi','question_ja','question_vi',
                                           'reply_ja','reply_vi','review_status','review_notes'])
        writer.writeheader()
        for unit,seed,extra_grammar,extra_kaiwa in zip(outline,seeds,grammar_extra,kaiwa_extra):
            writer.writerow({'unit_id':unit['unit_id'],'grammar_id':seed['grammar_id'],
                             'sentence_ja':seed['sentence'],'translation_vi':seed['vi'],
                             'choices':' | '.join(seed['options']),'answer':seed['options'][seed['answer']],
                             'explanation_vi':seed['explanation'],'question_ja':seed['question'],
                             'question_vi':seed['question_vi'],'reply_ja':seed['reply'],
                             'reply_vi':seed['reply_vi'],'review_status':'pending','review_notes':''})
            writer.writerow({'unit_id':unit['unit_id'],'grammar_id':seed['grammar_id'],
                             'sentence_ja':extra_grammar['sentence'],'translation_vi':extra_grammar['vi'],
                             'choices':' | '.join(extra_grammar['options']),'answer':extra_grammar['options'][0],
                             'explanation_vi':seed['explanation'],'question_ja':extra_kaiwa['question'],
                             'question_vi':extra_kaiwa['question_vi'],'reply_ja':extra_kaiwa['reply'],
                             'reply_vi':extra_kaiwa['reply_vi'],'review_status':'pending','review_notes':''})
    manifest={'version':'n4-25-grammar-kaiwa-seeds-v1','unit_count':25,'tasks':['sentential_grammar','guided_kaiwa'],
              'counts':{k:len(v) for k,v in splits.items()},'dataset_fingerprint':digest.hexdigest(),
              'split_by':'unit_id','training_completed':False,'automatic_publication':False,
              'quality':'assistant_authored_requires_teacher_review',
              'scope':'Two grammar questions and two dialogue seeds per unit; not a complete 25-lesson curriculum.'}
    (output/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return manifest


if __name__ == '__main__':
    print(json.dumps(build(),ensure_ascii=True))
