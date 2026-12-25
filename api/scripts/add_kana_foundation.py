"""Add an authored beginner milestone without renumbering the 25 N5 units."""
from copy import deepcopy
import json
from pathlib import Path
from sqlalchemy.orm import Session
from ..database import engine
from ..models.curriculum import CurriculumUnit, CurriculumItem, CurriculumExercise

UNIT_ID = 'intro-kana'
ROWS = [
    ('あいうえお', 'アイウエオ', 'a i u e o'),
    ('かきくけこ', 'カキクケコ', 'ka ki ku ke ko'),
    ('さしすせそ', 'サシスセソ', 'sa shi su se so'),
    ('たちつてと', 'タチツテト', 'ta chi tsu te to'),
    ('なにぬねの', 'ナニヌネノ', 'na ni nu ne no'),
    ('はひふへほ', 'ハヒフヘホ', 'ha hi fu he ho'),
    ('まみむめも', 'マミムメモ', 'ma mi mu me mo'),
    ('やゆよ', 'ヤユヨ', 'ya yu yo'),
    ('らりるれろ', 'ラリルレロ', 'ra ri ru re ro'),
    ('わをん', 'ワヲン', 'wa wo n'),
]
VOICED = [
    ('がぎぐげご', 'ガギグゲゴ', 'ga gi gu ge go'),
    ('ざじずぜぞ', 'ザジズゼゾ', 'za ji zu ze zo'),
    ('だぢづでど', 'ダヂヅデド', 'da ji zu de do'),
    ('ばびぶべぼ', 'バビブベボ', 'ba bi bu be bo'),
    ('ぱぴぷぺぽ', 'パピプペポ', 'pa pi pu pe po'),
]
COMBINATIONS = [
    ('きゃ きゅ きょ', 'キャ キュ キョ', 'kya kyu kyo'),
    ('しゃ しゅ しょ', 'シャ シュ ショ', 'sha shu sho'),
    ('ちゃ ちゅ ちょ', 'チャ チュ チョ', 'cha chu cho'),
    ('にゃ にゅ にょ', 'ニャ ニュ ニョ', 'nya nyu nyo'),
    ('ひゃ ひゅ ひょ', 'ヒャ ヒュ ヒョ', 'hya hyu hyo'),
    ('みゃ みゅ みょ', 'ミャ ミュ ミョ', 'mya myu myo'),
    ('りゃ りゅ りょ', 'リャ リュ リョ', 'rya ryu ryo'),
    ('ぎゃ ぎゅ ぎょ', 'ギャ ギュ ギョ', 'gya gyu gyo'),
    ('じゃ じゅ じょ', 'ジャ ジュ ジョ', 'ja ju jo'),
    ('びゃ びゅ びょ', 'ビャ ビュ ビョ', 'bya byu byo'),
    ('ぴゃ ぴゅ ぴょ', 'ピャ ピュ ピョ', 'pya pyu pyo'),
]
RULES = [
    {'title': 'Bắt đầu từ đâu?', 'text': 'Học Hiragana trước, rồi Katakana. Mỗi lần học 1–2 hàng, đọc to và viết lại từng chữ. Không cần thuộc tất cả trong một buổi. Kana là chữ ghi âm, mỗi chữ không có nghĩa riêng.'},
    {'title': 'Hai bảng chữ', 'text': 'Hiragana dùng cho nhiều từ tiếng Nhật và đuôi ngữ pháp. Katakana thường dùng cho từ mượn và tên nước ngoài. Ví dụ: ねこ (neko, mèo), カメラ (kamera, máy ảnh).'},
    {'title': 'Âm đục và âm bán đục', 'text': 'Dấu ゛ đổi k→g, s→z, t→d, h→b; dấu ゜ đổi h→p. Ví dụ か→が, は→ば→ぱ. じ/ぢ thường cùng đọc ji, ず/づ thường cùng đọc zu; không dùng chúng làm hai đáp án phân biệt cách đọc.'},
    {'title': 'Âm ghép với chữ nhỏ', 'text': 'き + ゃ nhỏ thành きゃ (kya), một nhịp. Phân biệt きや (ki-ya), hai nhịp. Các tổ hợp trong bảng âm ghép dùng ゃ・ゅ・ょ nhỏ.'},
    {'title': 'Âm ngắt っ・ッ', 'text': 'Chữ っ nhỏ tạo một nhịp ngắt trước phụ âm: きって (kitte, tem). Phân biệt つ (tsu) bình thường. Katakana dùng ッ, ví dụ ベッド (beddo, giường).'},
    {'title': 'Trường âm', 'text': 'Kéo dài nguyên âm thêm một nhịp: おかあさん (okaasan, mẹ), おにいさん (oniisan, anh trai), せんせい (sensei, giáo viên), がっこう (gakkou, trường học). Katakana thường dùng ー: コーヒー (koohii, cà phê).'},
    {'title': 'Cách đọc trợ từ', 'text': 'Khi làm trợ từ, は đọc wa, へ đọc e, を thường đọc o. Trong bảng chữ, tên/cách phiên tự cơ bản là ha, he, wo. Ví dụ わたしは (watashi wa). ん là một nhịp riêng; âm r tiếng Nhật là âm chạm nhẹ, không rung kéo dài.'},
]


def build():
    groups, items, questions = [], [], []
    for script, column in [('Hiragana', 0), ('Katakana', 1)]:
        for index, row in enumerate(ROWS):
            chars, sounds = list(row[column]), row[2].split()
            key = f'kana:{script.lower()}:{index}'
            groups.append({'script': script, 'characters': chars, 'romaji': sounds})
            items.append({'item_id': key, 'unit_id': UNIT_ID, 'level': 'N5', 'kind': 'vocab',
                          'source': {'word': ' '.join(chars), 'reading': ' '.join(chars), 'romaji': row[2]},
                          'translation_vi': f'Hàng {sounds[0]} · {script}', 'meaning_language': 'vi'})
            # One short recognition check per row; not a claim of full kana mastery.
            answer = chars[0]
            # Rotate the wrong choices so the answer is not the only unfamiliar kana.
            choices = [answer] + [ROWS[(index + step) % len(ROWS)][column][0] for step in (1, 3, 4)]
            offset = index % 4
            choices = choices[offset:] + choices[:offset]
            exercise_id = f'{UNIT_ID}:{script.lower()}:{index}:v1'
            questions.append({'exercise_id': exercise_id, 'unit_id': UNIT_ID, 'stage': 'vocab_test',
                              'target_item_ids': [key], 'type': 'multiple_choice_cloze',
                              'prompt': f'Chọn chữ {script} có cách đọc “{sounds[0]}”.',
                              'options': [{'id': k, 'text': v} for k, v in zip('abcd', choices)],
                              'accepted_answers': ['abcd'[choices.index(answer)]],
                              'explanation_vi': f'{answer} đọc là {sounds[0]}. Hàng này: ' + ' · '.join(f'{c} ({r})' for c, r in zip(chars, sounds)),
                              'review_status': 'authored_kana_foundation', 'official_exam': False,
                              'lesson_priority': index + (0 if column == 0 else 10)})
    extras = []
    for title, rows, spaced in [('Âm đục và bán đục', VOICED, False), ('Âm ghép', COMBINATIONS, True)]:
        for row in rows:
            extras.append({'section': title, 'hiragana': row[0].split() if spaced else list(row[0]),
                           'katakana': row[1].split() if spaced else list(row[1]), 'romaji': row[2].split()})
    unit = {'unit_id': UNIT_ID, 'level': 'N5', 'sequence': 0, 'lesson_kind': 'kana_foundation',
            'title_vi': 'Bảng chữ cái Hiragana và Katakana',
            'objective_vi': 'Làm quen mặt chữ, cách đọc và các quy tắc âm cơ bản trước khi học từ vựng N5.',
            'status': 'published_foundation', 'prerequisite_unit_ids': [],
            'learning_stages': ['flashcards', 'vocab_test'],
            'vocab_ids': [i['item_id'] for i in items], 'grammar_ids': [], 'kanji_ids': [],
            'kana_groups': groups, 'kana_extras': extras, 'kana_rules': RULES,
            'assessment_note_vi': '20 câu làm quen, mỗi hàng một câu; tiếp tục ôn từng chữ để đọc thành thạo.',
            'shadowing': {'status': 'deferred'}, 'active_exercise_ids': [q['exercise_id'] for q in questions]}
    return {'unit': unit, 'items': items, 'exercises': questions}


def install(db):
    bundle = build()
    db.merge(CurriculumUnit(id=UNIT_ID, content=bundle['unit']))
    db.flush()
    for item in bundle['items']:
        db.merge(CurriculumItem(id=item['item_id'], unit_id=UNIT_ID, content=item))
    for question in bundle['exercises']:
        db.merge(CurriculumExercise(id=question['exercise_id'], unit_id=UNIT_ID, stage='vocab_test', content=question))
    first = db.get(CurriculumUnit, 'n5-u001')
    if first:
        content = deepcopy(first.content)
        content['prerequisite_unit_ids'] = list(dict.fromkeys([UNIT_ID] + content.get('prerequisite_unit_ids', [])))
        first.content = content
    db.commit()
    return {'foundation': UNIT_ID, 'groups': len(bundle['items']), 'questions': len(bundle['exercises'])}


if __name__ == '__main__':
    output = Path(__file__).resolve().parents[1] / 'data/kana_foundation.private.json'
    output.write_text(json.dumps(build(), ensure_ascii=False, indent=2), encoding='utf-8')
    with Session(engine) as db:
        print(install(db))
