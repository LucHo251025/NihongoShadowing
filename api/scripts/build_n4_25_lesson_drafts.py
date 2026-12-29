"""Assemble traceable N4 lesson drafts; this never publishes to learners."""
from collections import Counter, defaultdict
from copy import deepcopy
import csv
import json
from pathlib import Path
from zipfile import ZipFile
from ..services.n4_artifacts import read_n4_text

DATA=Path(__file__).resolve().parents[1]/'data'
OUT=DATA/'n4_25_lesson_drafts'


def build(output=OUT):
    outline=json.loads(read_n4_text(DATA/'n4_25_training_drafts/unit_outline.json'))
    notes=json.loads(read_n4_text(DATA/'n4_25_editorial_notes.json'))
    seeds=json.loads(read_n4_text(DATA/'n4_25_grammar_kaiwa_seeds.json'))
    context_vocab=json.loads(read_n4_text(DATA/'n4_25_context_vocab.json'))
    with ZipFile(DATA/'curriculum_dataset.zip') as archive:
        items={row['item_id']:row for row in (json.loads(line) for line in archive.read('items.jsonl').decode('utf-8').splitlines())}
    by_word=defaultdict(set)
    context_index=defaultdict(list)
    for key,row in items.items():
        if row['level'] in ('N4','N5') and row['kind']=='vocab':
            for word in [row['source']['word'],*row['source'].get('other_forms',[])]:
                context_index[(word,row['source'].get('reading'))].append(key)
        if row['level']=='N4' and row['kind']=='vocab':
            for word in [row['source']['word'],*row['source'].get('other_forms',[])]:
                by_word[word].add(key)
    authored={}
    source_lessons=json.loads((DATA/'n4_kaiwa_lessons.json').read_text(encoding='utf-8'))['lessons']
    for lesson in source_lessons:
        for word,meaning,example,translation,tip in lesson['words']:
            matches=by_word[word]
            if len(matches)!=1:
                raise ValueError('Ambiguous authored vocabulary '+word)
            key=next(iter(matches))
            note={'word':word,'meaning_vi':meaning,'usage_vi':tip,
                  'example_ja':example,'example_vi':translation,
                  'review_status':'assistant_authored_requires_teacher_review'}
            if key in authored and authored[key]!=note:
                raise ValueError('Conflicting authored vocabulary '+key)
            authored[key]=note
    meaning_drafts=json.loads(read_n4_text(DATA/'n4_25_vocabulary_vi_drafts.json'))
    drafted_meanings={}
    for word,meaning in meaning_drafts.items():
        matches=by_word[word]
        if len(matches)!=1 or not isinstance(meaning,str) or not meaning.strip():
            raise ValueError('Invalid or ambiguous vocabulary meaning '+word)
        key=next(iter(matches))
        if key in authored or key in drafted_meanings:
            raise ValueError('Vocabulary meaning overlaps another authored note '+word)
        drafted_meanings[key]={'word':word,'meaning_vi':meaning,
                               'review_status':'assistant_draft_requires_teacher_review'}
    training=[]
    for split in ('train','validation','test'):
        training.extend(json.loads(line) for line in read_n4_text(DATA/'n4_25_grammar_kaiwa_drafts'/f'{split}.jsonl').splitlines() if line)
    if not len(outline)==len(notes)==len(seeds)==len(context_vocab)==25:
        raise ValueError('Expected 25 draft groups')
    lessons=[]
    for unit,note,seed,context in zip(outline,notes,seeds,context_vocab):
        uid=unit['unit_id']
        if any(not note.get(key) for key in ('formation','goal','tip')) or seed['grammar_id'] not in unit['grammar_ids']:
            raise ValueError('Missing or ungrounded editorial note for '+uid)
        vocab=[]; grammar=[]
        for item_id,kind,dest in [(i,'vocab',vocab) for i in unit['vocab_ids']]+[(i,'grammar',grammar) for i in unit['grammar_ids']]:
            row=items.get(item_id)
            if not row or row['kind']!=kind or row['level']!='N4':
                raise ValueError('Wrong source item '+item_id)
            source=deepcopy(row['source'])
            # Source examples may be English-only: retain language and provenance explicitly.
            entry={'source_item_id':item_id,'license':row.get('license'),'source':source,
                   'translation_vi':row.get('translation_vi'),'review_status':'pending'}
            if kind=='vocab' and item_id in authored:
                entry['translation_vi']=authored[item_id]['meaning_vi']
                entry['vocabulary_note']=deepcopy(authored[item_id])
                entry['review_status']='assistant_authored_requires_teacher_review'
            elif kind=='vocab' and item_id in drafted_meanings:
                entry['translation_vi']=drafted_meanings[item_id]['meaning_vi']
                entry['meaning_draft']=deepcopy(drafted_meanings[item_id])
                entry['review_status']='assistant_draft_requires_teacher_review'
            dest.append(entry)
        practice=[]
        for row in training:
            if row['unit_id'] != uid:
                continue
            request=json.loads(row['messages'][1]['content']); answer=json.loads(row['messages'][2]['content'])
            if any(key not in unit['grammar_ids'] for key in row['source_item_ids']):
                raise ValueError('Practice target does not belong to lesson')
            practice.append({'task':row['task'],'source_item_ids':row['source_item_ids'],
                             'request':request,'answer':answer,'review_status':'pending'})
        if Counter(p['task'] for p in practice)!={'sentential_grammar':2,'guided_kaiwa':2}:
            raise ValueError('Expected two grammar and two dialogue seeds for '+uid)
        if len(context)!=2 or any(len(word)!=3 or not all(isinstance(v,str) and v.strip() for v in word) for word in context):
            raise ValueError('Expected two contextual words with reading and meaning for '+uid)
        related=[]
        for word,reading,meaning in context:
            matches=sorted(set(context_index[(word,reading)]))
            related.append({'word':word,'reading':reading,'meaning_vi':meaning,'source_item_ids':matches,
                            'provenance':'assistant_authored_with_corpus_match' if matches else 'assistant_authored_unmatched',
                            'review_status':'assistant_draft_requires_teacher_review'})
        lessons.append({'unit_id':uid,'source_topics_vi':unit['source_topics_vi'],
                        'source_units':unit['source_units'],'status':'draft_not_available_to_learners',
                        'learning_objective_vi':note['goal'],
                        'featured_grammar':{'source_item_id':seed['grammar_id'],
                                            'formation_vi':note['formation'],'meaning_vi':seed['explanation'],
                                            'tip_vi':note['tip'],
                                            'example_ja':seed['sentence'].replace('（　）',seed['options'][seed['answer']]),
                                            'example_vi':seed['vi'],
                                            'review_status':'assistant_edited_requires_teacher_review'},
                        'study_steps_vi':['Xem mẫu ngữ pháp và ví dụ, rồi đọc thành tiếng.',
                                          'Làm hai câu luyện tập và xem giải thích.',
                                          'Trả lời hai tình huống hội thoại bằng tiếng Nhật.',
                                          'Ôn lại các từ vựng sau khi đã bổ sung nghĩa tiếng Việt.'],
                        'context_vocabulary':related,
                        'vocabulary':vocab,'grammar':grammar,'practice':practice,
                        'review_requirements':['kiểm tra và bổ sung nghĩa tiếng Việt',
                                               'kiểm tra độ khó, ngữ pháp và đáp án',
                                               'biên soạn thêm bài tập và hội thoại',
                                               'duyệt nguồn, ví dụ và cách chia bài']})
    output=Path(output);output.mkdir(parents=True,exist_ok=True)
    for lesson in lessons:
        (output/f"{lesson['unit_id']}.json").write_text(json.dumps(lesson,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    with (output/'review_index.csv').open('w',encoding='utf-8-sig',newline='') as f:
        fields=['unit_id','topics','objective','grammar_id','formation','meaning','example_ja',
                'example_vi','vocab_source_count','grammar_source_count','practice_count','review_status','notes']
        writer=csv.DictWriter(f,fieldnames=fields);writer.writeheader()
        for lesson in lessons:
            g=lesson['featured_grammar']
            writer.writerow({'unit_id':lesson['unit_id'],'topics':' / '.join(lesson['source_topics_vi']),
                             'objective':lesson['learning_objective_vi'],'grammar_id':g['source_item_id'],
                             'formation':g['formation_vi'],'meaning':g['meaning_vi'],
                             'example_ja':g['example_ja'],'example_vi':g['example_vi'],
                             'vocab_source_count':len(lesson['vocabulary']),
                             'grammar_source_count':len(lesson['grammar']),
                             'practice_count':len(lesson['practice']),'review_status':'pending','notes':''})
    manifest={'version':'n4-25-lessons-draft-v1','unit_count':len(lessons),
              'vocab_source_items':sum(len(x['vocabulary']) for x in lessons),
              'vocab_with_vietnamese_notes':sum('vocabulary_note' in v for x in lessons for v in x['vocabulary']),
              'vocab_with_meaning_drafts':sum('meaning_draft' in v for x in lessons for v in x['vocabulary']),
              'grammar_source_items':sum(len(x['grammar']) for x in lessons),
              'featured_grammar_notes':sum(bool(x['featured_grammar']) for x in lessons),
              'context_vocabulary_entries':sum(len(x['context_vocabulary']) for x in lessons),
              'context_entries_unmatched':sum(not v['source_item_ids'] for x in lessons for v in x['context_vocabulary']),
              'authored_practice_items':sum(len(x['practice']) for x in lessons),
              'status':'draft_not_available_to_learners', 'published':False,
              'source':'Bundled OpenJLPT corpus CC-BY-SA-4.0; assistant-authored practice',
              'limitations':'Raw source grouping; Vietnamese translation, instructional ordering, pedagogy and teacher language review remain incomplete.'}
    (output/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return manifest


if __name__=='__main__':
    print(json.dumps(build(),ensure_ascii=True))
