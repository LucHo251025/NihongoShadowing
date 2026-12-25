import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/features/curriculum/presentation/vocabulary_reading.dart';
import 'package:flutter_application_1/features/curriculum/presentation/quiz_cheer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/curriculum_screen.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';
import 'dart:convert';

class WordMarkApi extends FakeCurriculumApi implements FlashcardMarkApi {
  WordMarkApi() {
    action = 'flashcards';
  }

  final marks = <String>{};

  @override
  Future<Map<String, dynamic>> progress() async {
    final result = await super.progress();
    (result['state'] as Map)['flashcard_marks'] = marks.toList();
    return result;
  }

  @override
  Future<List<String>> setFlashcardMark(String itemId, bool needsReview) async {
    if (needsReview) {
      marks.add(itemId);
    } else {
      marks.remove(itemId);
    }
    return marks.toList();
  }
}

class ThreeCardsApi extends WordMarkApi {
  @override
  Future<Map<String, dynamic>> unit() async {
    final bundle = await super.unit();
    (bundle['unit'] as Map)['vocab_ids'] = ['v1', 'v2', 'v3'];
    (bundle['items'] as List).addAll(<Map<String, Object>>[
      {'item_id': 'v2', 'translation_vi': 'nhà',
        'source': {'word': '家', 'reading': 'いえ'}},
      {'item_id': 'v3', 'translation_vi': 'sách',
        'source': {'word': '本', 'reading': 'ほん'}},
    ]);
    return bundle;
  }
}

class InteractiveCurriculumApi extends FakeCurriculumApi {
  @override
  Future<Map<String, dynamic>> unit() async {
    final bundle = await super.unit();
    (bundle['unit'] as Map)['sequence'] = 2;
    final grammar = (bundle['items'] as List)[1] as Map;
    grammar['lesson'] = {
      'meaning_vi': 'Nêu chủ đề bằng は.',
      'formation_vi': 'Chủ đề + は + thông tin',
      'tip_vi': 'Trợ từ は đọc là wa.',
      'examples': [
        {'ja': '私は学生です。', 'reading': 'わたしはがくせいです。', 'vi': 'Tôi là sinh viên.'},
      ],
    };
    return bundle;
  }

  @override
  Future<Map<String, dynamic>> questions(String stage) async => {
        'questions': [
          {
            'exercise_id': '$stage-question',
            'answered': false,
            'prompt':
                stage == 'integration' ? 'Xếp câu với ô sao.' : 'Chọn đáp án.',
            'type':
                stage == 'integration' ? 'star_order' : 'multiple_choice_cloze',
            'sentence_ja': stage == 'vocab_test' ? '私は（　）です。' : '私（　）学生です。',
            'translation_vi': 'Tôi là sinh viên.',
            'prefix': '',
            'suffix': '。',
            'star_index': 2,
            'options': stage == 'integration'
                ? [
                    {'id': 'a', 'text': 'です'},
                    {'id': 'b', 'text': '学生'},
                    {'id': 'c', 'text': '私'},
                    {'id': 'd', 'text': 'は'},
                  ]
                : stage == 'vocab_test'
                    ? [
                        {'id': 'a', 'text': '先生'},
                        {'id': 'b', 'text': '学生'},
                        {'id': 'c', 'text': '名前'},
                        {'id': 'd', 'text': '友達'},
                      ]
                    : [
                        {'id': 'a', 'text': 'は'},
                        {'id': 'b', 'text': 'の'},
                        {'id': 'c', 'text': 'が'},
                        {'id': 'd', 'text': 'を'},
                      ],
          }
        ],
      };
}

class AnnotatedQuizApi extends InteractiveCurriculumApi {
  AnnotatedQuizApi() { action = 'vocab_test'; }
  @override
  Future<Map<String, dynamic>> questions(String stage) async => {
    ...await super.questions(stage),
    'furigana': {'course_level':'N5', 'texts': {
      '学生': [{'text':'学生','reading':'がくせい','level':'N5'}],
      '私は（　）です。': [{'text':'私','reading':'わたし','level':'N5'}, {'text':'は（　）です。'}],
    }},
  };
}

class RetryCurriculumApi extends InteractiveCurriculumApi {
  RetryCurriculumApi() {
    action = 'remediate';
  }

  @override
  Future<Map<String, dynamic>> progress() async => {
        'state': {
          'vocab_test': {
            'round': 1,
            'first_attempt_accuracy': 4 / 6,
            'round_accuracy': 4 / 6,
          }
        },
        'next_action': {
          'action': action,
          'stage': 'vocab_test',
          'round': action == 'remediate' ? 1 : 2,
          'incorrect_item_ids': ['v1'],
        },
      };

  @override
  Future<Map<String, dynamic>> questions(String stage) async {
    final response = await super.questions(stage);
    final first = (response['questions'] as List).first as Map;
    return {
      'questions': [
        first,
        {...first, 'exercise_id': 'other-question'}
      ],
      'retained_correct': 4,
      'bank_total': 6,
    };
  }
}

class FakeCurriculumApi implements CurriculumApi {
  String action = 'complete_prerequisites';
  bool failOnce = false;
  final List<Map<String, dynamic>> submissions = [];

  @override
  Future<Map<String, dynamic>> unit() async => {
        'unit': {
          'vocab_ids': ['v1'],
          'grammar_ids': ['g1'],
          'objective_vi': 'Giới thiệu bản thân.',
          'attribution': 'OpenJLPT',
          'shadowing': {
            'script': [
              {
                'speaker': 'A',
                'ja': '私は学生です。',
                'reading': 'わたしはがくせいです。',
                'vi': 'Tôi là sinh viên.'
              },
            ]
          },
        },
        'items': [
          {
            'item_id': 'v1',
            'translation_vi': 'sinh viên',
            'source': {'word': '学生', 'reading': 'がくせい'}
          },
          {
            'item_id': 'g1',
            'explanation_vi': 'Kết thúc câu lịch sự.',
            'source': {'pattern': 'です', 'formation': 'N + です'}
          },
        ],
      };
  @override
  Future<Map<String, dynamic>> progress() async => {
        'state': action == 'session_complete'
            ? {
                for (final stage in [
                  'vocab_test',
                  'grammar_test',
                  'integration'
                ])
                  stage: {
                    'completed': true,
                    'mastery_accuracy': 1.0,
                    'first_attempt_accuracy': 0.8
                  },
              }
            : {},
        'next_action': {'action': action, 'stage': action, 'round': 1}
      };
  @override
  Future<List<dynamic>> reviews() async => [];
  @override
  Future<List<dynamic>> mistakes() async => [];
  @override
  Future<Map<String, dynamic>> questions(String stage) async => {
        'questions': [
          {
            'exercise_id': '$stage-question',
            'prompt': 'Nhập câu trả lời cho $stage.',
            'answered': false
          },
        ]
      };
  @override
  Future<void> confirmKana() async {
    action = 'flashcards';
  }

  @override
  Future<void> acknowledge(String stage) async {
    action = switch (stage) {
      'flashcards' => 'vocab_test',
      'grammar_lesson' => 'grammar_test',
      _ => 'session_complete',
    };
  }

  @override
  Future<void> retry(String stage) async {
    action = stage;
  }

  @override
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body,
      {bool review = false}) async {
    submissions.add(Map.of(body));
    if (failOnce) {
      failOnce = false;
      throw Exception('network unavailable');
    }
    action = switch (action) {
      'vocab_test' => 'grammar_lesson',
      'grammar_test' => 'integration',
      _ => 'session_complete'
    };
    return {
      'correct': true,
      'accepted_answers': ['がくせい'],
      'explanation_vi': 'Đã đối chiếu đáp án.',
      'stage_result': {'answered': 1, 'total': 1},
      'next_action': {'action': action}
    };
  }
}

class MilestoneApi extends FakeCurriculumApi {
  MilestoneApi(this.count) { action = 'vocab_test'; }
  final int count;
  @override
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body, {bool review = false}) async => {
    'correct': false,
    'accepted_answers': ['学生'],
    'stage_result': {'answered': count, 'total': 15},
  };
}

class JapaneseTitleApi extends FakeCurriculumApi {
  JapaneseTitleApi() { action = 'flashcards'; }

  @override
  Future<Map<String, dynamic>> unit() async {
    final bundle = await super.unit();
    bundle['unit'] = <String, dynamic>{
      ...(bundle['unit'] as Map),
      'unit_id': 'n5-25-u003',
      'sequence': 3,
      'level': 'N5',
      'title_vi': 'Nhà cửa và địa điểm',
      'objective_vi': 'Luyện các mẫu câu và từ vựng trong bài.',
      'status': 'practice_beta_requires_teacher_review',
    };
    return bundle;
  }
}

class ImmediateVocabularyApi extends InteractiveCurriculumApi {
  int answered = 0;
  ImmediateVocabularyApi() { action = 'vocab_test'; }

  @override
  Future<Map<String, dynamic>> questions(String stage) async {
    final response = await super.questions(stage);
    final q = (response['questions'] as List).first as Map;
    return {'questions': [
      {...q, 'exercise_id': 'q1', 'answered': answered >= 1},
      {...q, 'exercise_id': 'q2', 'answered': answered >= 2},
    ]};
  }

  @override
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body, {bool review = false}) async {
    submissions.add(Map.of(body));
    answered++;
    if (answered == 1) {
      return {
        'correct': false, 'answer_display': '先生', 'accepted_answers': ['学生'],
        'explanation_vi': 'Giải thích câu một.',
        'vocabulary_reason_vi': '学生 là người đang đi học.',
        'completed_sentence_ja': '私は学生です。',
        'stage_result': {'answered': 1, 'total': 2}
      };
    }
    action = 'grammar_lesson';
    return {
      'feedback_deferred': false, 'round_complete': true,
      'correct': true, 'accepted_answers': ['学生'],
      'explanation_vi': 'Giải thích câu hai.',
      'stage_result': {'answered': 2, 'total': 2, 'round_accuracy': 0.5},
      'round_results': [
        {'correct': false, 'question': {'sentence_ja': 'Câu một'}, 'answer_display': '先生', 'accepted_answers': ['学生'], 'explanation_vi': 'Giải thích câu một.'},
        {'correct': true, 'question': {'sentence_ja': 'Câu hai'}, 'answer_display': '学生', 'accepted_answers': ['学生'], 'explanation_vi': 'Giải thích câu hai.'},
      ],
    };
  }
}

class MarkedMistakeVocabularyApi extends ImmediateVocabularyApi
    implements MistakeMarkApi {
  final marks = <String>{};

  @override
  Future<List<String>> setMistakeMark(String exerciseId, bool marked) async {
    if (marked) {
      marks.add(exerciseId);
    } else {
      marks.remove(exerciseId);
    }
    return marks.toList();
  }

  @override
  Future<List<dynamic>> mistakes() async => [
    {
      'exercise_id': 'q1',
      'timestamp': '2026-11-30T00:00:00Z',
      'sentence_ja': '私は（　）です。',
      'answer_display': '先生',
      'accepted_answers': ['学生'],
      'vocabulary_reason_vi': '学生 là người đang đi học.',
      'marked': marks.contains('q1'),
    },
  ];
}

class VietnameseVocabularyApi extends FakeCurriculumApi {
  static const note = {
    'word': 'ズボン', 'reading': 'ズボン', 'romaji': 'zubon',
    'meaning_vi': 'quần dài', 'usage_vi': 'Mặc quần dùng 履く（はく）.',
    'example': {'ja': 'このズボンは少し長いです。', 'vi': 'Chiếc quần này hơi dài.'},
  };

  @override
  Future<Map<String, dynamic>> unit() async {
    final data = await super.unit();
    final item = (data['items'] as List).first as Map;
    item['source'] = {'word': 'ズボン', 'reading': 'ズボン', 'romaji': 'zubon'};
    item['translation_vi'] = 'quần dài';
    item['vocabulary_note'] = note;
    return data;
  }

  @override
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body, {bool review = false}) async {
    final response = await super.submit(body, review: review);
    return {...response, 'accepted_answers': ['ズボン'], 'vocabulary_notes': [note]};
  }
}

Future<void> press(WidgetTester tester, String text) async {
  await tester.pumpAndSettle();
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> flipCard(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('flashcard-face'));
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  await tester.tap(card);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Bottom left controls go back and next one card at a time', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ThreeCardsApi();
    expect((await api.unit())['items'], hasLength(4));
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    final back = find.byKey(const ValueKey('flashcard-back'));
    final next = find.byKey(const ValueKey('flashcard-next'));
    Future<void> navigate(Finder control) async {
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<OutlinedButton>(back).onPressed, isNull);
    expect(find.text('Lật thẻ'), findsNothing);
    expect(find.text('Lật lại'), findsNothing);
    final face = find.byKey(const ValueKey('flashcard-face'));
    expect(tester.getRect(back).left, closeTo(tester.getRect(face).left, 1));
    expect(tester.getRect(back).top, greaterThan(tester.getRect(face).bottom));
    expect(tester.getRect(back).top, closeTo(tester.getRect(next).top, 1));
    expect(tester.getRect(back).right, lessThan(tester.getRect(next).left));
    await flipCard(tester);
    await navigate(next);
    expect(find.text('Thẻ từ 2/3'), findsOneWidget);
    expect(find.text('家'), findsOneWidget);
    expect(find.text('いえ'), findsNothing);
    await navigate(next);
    expect(find.text('Thẻ từ 3/3'), findsOneWidget);
    // On the last card, Next reveals the card and shows the step's
    // continue button instead of staying disabled.
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await navigate(next);
    expect(find.text('Thẻ từ 3/3'), findsOneWidget);
    expect(find.text('Luyện đọc từ vựng').hitTestable(), findsOneWidget);
    await navigate(back);
    expect(find.text('Thẻ từ 2/3'), findsOneWidget);
    expect(find.text('家'), findsOneWidget);
    expect(find.text('いえ'), findsNothing);
    await navigate(back);
    expect(find.text('Thẻ từ 1/3'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(back).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets('A tap flips both ways without revealing the reading on the front', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: WordMarkApi())));
    await press(tester, '学生');
    expect(find.text('がくせい'), findsOneWidget);
    expect(find.text('学生'), findsNothing);
    await press(tester, 'がくせい');
    expect(find.text('学生'), findsOneWidget);
    expect(find.text('がくせい'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reading only counts a recording that was actually made', (tester) async {
    final attempts = <String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: VocabularyReading(items: const [
        {'item_id':'a','source':{'word':'学生','reading':'がくせい'}},
        {'item_id':'b','source':{'word':'家','reading':'いえ'}},
      ], onListen: (_) {}, quizNext: true, onFinish: () {},
        onRecord: (item) async {
          attempts.add(item['source']['word']);
          return attempts.length > 1;
        }),
    ))));
    await press(tester, 'Thu âm từ này');
    expect(find.text('Từ tiếp theo'), findsNothing);
    await press(tester, 'Thu âm từ này');
    await press(tester, 'Từ tiếp theo');
    await press(tester, 'Thu âm từ này');
    await press(tester, 'Hoàn tất lượt luyện đọc');
    expect(attempts, ['学生','学生','家']);
    expect(find.text('Đã thu âm 2/2 từ.'), findsOneWidget);
  });

  test('Mochi streak resets on a different result and cheers every five', () {
    final streak = AnswerStreak();
    for (var i = 0; i < 4; i++) {
      expect(streak.add(true), isNull);
    }
    expect(streak.add(true), CheerKind.correct);
    expect(streak.add(false), isNull);
    for (var i = 0; i < 3; i++) {
      expect(streak.add(false), isNull);
    }
    expect(streak.add(false), CheerKind.incorrect);
    streak.reset();
    expect(streak.add(false), isNull);
  });

  testWidgets('Mochi uses different encouragement for correct and incorrect streaks', (tester) async {
    const channel = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => 1);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: QuizCheer(
      answered: 5, total: 15, kind: CheerKind.correct))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đúng liên tiếp'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: QuizCheer(
      key: ValueKey('wrong'), answered: 5, total: 15, kind: CheerKind.incorrect))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không sao đâu'), findsOneWidget);
  });
  testWidgets('Lesson header shows a short Japanese title', (tester) async {
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: JapaneseTitleApi())));
    await tester.pumpAndSettle();
    expect(find.text('家と場所'), findsOneWidget);
    expect(find.text('N5 · 03'), findsOneWidget);
    expect(find.text('Nhà cửa và địa điểm'), findsNothing);
    expect(find.text('Luyện các mẫu câu và từ vựng trong bài.'), findsNothing);
    expect(find.textContaining('Bước 1/'), findsOneWidget);
  });

  testWidgets('Marked flashcard reopens in meaning-first review and can be cleared', (tester) async {
    final api = WordMarkApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    Future<void> tapLabel(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    await flipCard(tester);
    await tapLabel('Chưa nhớ');
    expect(api.marks, {'v1'});
    await tester.tap(find.byTooltip('Tải lại tiến độ'));
    await tester.pumpAndSettle();
    await tapLabel('Ôn từ đã đánh dấu (1)');
    expect(find.text('sinh viên'), findsOneWidget);
    expect(find.text('学生'), findsNothing);
    await flipCard(tester);
    expect(find.text('学生'), findsOneWidget);
    await tapLabel('Đã nhớ');
    expect(api.marks, isEmpty);
    expect(find.text('Đã ôn xong lượt này'), findsOneWidget);
  });
  testWidgets('Quiz receives furigana for the sentence and choices without revealing the answer', (tester) async {
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: AnnotatedQuizApi())));
    await tester.pumpAndSettle();
    expect(find.text('わたし'), findsOneWidget);
    expect(find.text('がくせい'), findsOneWidget);
    final choice = find.ancestor(of: find.text('学生'), matching: find.byType(InkWell)).first;
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(find.text('Kiểm tra đáp án'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kiểm tra đáp án')).onPressed, isNotNull);
    expect(find.textContaining('Đáp án:'), findsNothing);
    expect(find.text('Chính xác'), findsNothing);
  });
  testWidgets('Quiz question and choices remain readable at phone width', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: AnnotatedQuizApi())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('CÂU HỎI'), findsOneWidget);
    expect(find.text('がくせい'), findsOneWidget);
    await press(tester, '学生');
    expect(tester.takeException(), isNull);
  });
  testWidgets('Vocabulary corrects each answer before moving on and shows the final score', (tester) async {
    final api = ImmediateVocabularyApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    await press(tester, '先生');
    expect(find.textContaining('Đáp án:'), findsNothing);
    await press(tester, 'Kiểm tra đáp án');
    expect(find.text('Cùng xem lại'), findsOneWidget);
    expect(find.text('Bạn đã chọn: 先生'), findsOneWidget);
    expect(find.text('Đáp án đúng: 学生'), findsOneWidget);
    expect(find.text('Vì sao chọn đáp án này?'), findsOneWidget);
    expect(find.text('学生 là người đang đi học.'), findsOneWidget);
    expect(find.text('Câu hoàn chỉnh: 私は学生です。'), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.textContaining('50%'), findsNothing);
    await press(tester, 'Câu tiếp theo');
    expect(find.text('Câu 2/2 · Lượt 1'), findsOneWidget);
    await press(tester, '学生');
    await press(tester, 'Kiểm tra đáp án');
    expect(find.text('Chính xác'), findsOneWidget);
    await press(tester, 'Xem kết quả lượt này');
    expect(find.text('Kết quả trắc nghiệm từ vựng'), findsOneWidget);
    expect(find.text('Đúng 1/2 câu · 50%'), findsOneWidget);
    await press(tester, 'Câu 1 · Chưa đúng');
    expect(find.text('Bạn chọn: 先生'), findsOneWidget);
    expect(find.text('Đáp án: 学生'), findsOneWidget);
    expect(find.text('Giải thích câu một.'), findsOneWidget);
    await press(tester, 'Tiếp tục');
    expect(find.text('Ngữ pháp 1/1'), findsOneWidget);
  });
  testWidgets('Wrong answer can be marked and reopened in mistake history', (tester) async {
    final api = MarkedMistakeVocabularyApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    await press(tester, '先生');
    await press(tester, 'Kiểm tra đáp án');
    await press(tester, 'Đánh dấu lỗi để xem lại');
    expect(api.marks, {'q1'});
    await press(tester, 'Lịch sử lỗi · 1');
    final savedMistake = find.byKey(const ValueKey('mistake-q1-2026-11-30T00:00:00Z'));
    await tester.ensureVisible(savedMistake);
    await tester.tap(savedMistake);
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã chọn: 先生'), findsNWidgets(2));
    expect(find.text('Đáp án đúng: 学生'), findsNWidgets(2));
    expect(find.text('学生 là người đang đi học.'), findsNWidgets(2));
    await press(tester, 'Bỏ đánh dấu');
    expect(api.marks, isEmpty);
  });

  testWidgets('Vocabulary meaning pronunciation and usage appear on card and feedback', (tester) async {
    final api = VietnameseVocabularyApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Phiên âm: zubon'), findsNothing);
    await flipCard(tester);
    expect(find.text('Nghĩa tiếng Việt: quần dài'), findsOneWidget);
    expect(find.text('Phiên âm: zubon'), findsOneWidget);
    expect(find.textContaining('Mặc quần dùng 履く'), findsOneWidget);
    expect(find.text('Chiếc quần này hơi dài.'), findsOneWidget);
    api.action = 'vocab_test';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('quần dài'), findsNothing);
    await tester.enterText(find.byType(TextField), 'ズボン');
    await press(tester, 'Kiểm tra đáp án');
    expect(find.text('ズボン · quần dài'), findsOneWidget);
    expect(find.text('Cách đọc: ズボン · zubon'), findsOneWidget);
    expect(find.text('Chiếc quần này hơi dài.'), findsOneWidget);
  });
  testWidgets('Example audio button fits a narrow callout', (tester) async {
    final api = VietnameseVocabularyApi()..action = 'vocab_test';
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ズボン');
    await press(tester, 'Kiểm tra đáp án');

    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Nghe ví dụ'),
    );
    expect(button.onPressed, isNotNull);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 38, child: button)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Nghe ví dụ'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
  });

  testWidgets('Results return to the roadmap route', (tester) async {
    final api = FakeCurriculumApi()..action = 'session_complete';
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => CurriculumScreen(api: api))),
                    child: const Text('Lộ trình học'))))));
    await press(tester, 'Lộ trình học');
    expect(find.text('100%'), findsNWidgets(3));
    await press(tester, 'Quay về lộ trình học');
    expect(find.text('Lộ trình học'), findsOneWidget);
    expect(find.byType(CurriculumScreen), findsNothing);
  });

  testWidgets(
      'Retry explains retained results and uses a light learning surface',
      (tester) async {
    final api = RetryCurriculumApi();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: CurriculumScreen(api: api),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Làm lại các câu sai'), findsOneWidget);
    await press(tester, 'Làm lại các câu sai');
    expect(find.text('Câu 1/2 · Lượt 2'), findsOneWidget);
    expect(find.textContaining('Đã giữ kết quả 4 câu đúng'), findsOneWidget);
    final context = tester.element(find.text('Chọn đáp án.'));
    expect(Theme.of(context).brightness, Brightness.light);
  });

  testWidgets(
      'Choice quiz, structured grammar and star ordering use interactive controls',
      (tester) async {
    final api = InteractiveCurriculumApi()
      ..action = 'vocab_test'
      ..failOnce = true;
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('N5 · 02'), findsOneWidget);
    expect(find.text('Tôi là sinh viên.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await press(tester, 'Kiểm tra đáp án');
    expect(api.submissions, isEmpty);
    await press(tester, '学生');
    await press(tester, 'Kiểm tra đáp án');
    await press(tester, 'Gửi lại câu trả lời');
    expect(api.submissions[0]['answer'], 'b');
    expect(api.submissions[0], api.submissions[1]);
    await press(tester, 'Tiếp tục');
    expect(find.text('Nêu chủ đề bằng は.'), findsOneWidget);
    expect(find.text('わたしはがくせいです。'), findsOneWidget);
    await press(tester, 'Đã học xong • Tiếp tục');
    await press(tester, 'は');
    await press(tester, 'Kiểm tra đáp án');
    expect(api.submissions.last['answer'], 'a');
    await press(tester, 'Tiếp tục');
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await press(tester, 'Kiểm tra đáp án');
    expect(api.submissions.length, 3);
    for (final fragment in ['私', 'は', '学生', 'です']) {
      await press(tester, fragment);
    }
    await press(tester, 'Kiểm tra đáp án');
    expect(jsonDecode(api.submissions.last['answer'] as String),
        ['c', 'd', 'b', 'a']);
  });

  testWidgets('Learner completes lesson without shadowing and sees results',
      (tester) async {
    final api = FakeCurriculumApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('学生'), findsOneWidget);
    expect(find.text('がくせい'), findsNothing);
    await flipCard(tester);
    expect(find.text('がくせい'), findsOneWidget);
    expect(find.text('Nghĩa tiếng Việt: sinh viên'), findsOneWidget);
    expect(find.text('Nghe'), findsOneWidget);
    await press(tester, 'Tôi đọc được kana · Luyện đọc');
    expect(find.text('Thu âm từ này'), findsOneWidget);
    expect(api.action, 'vocab_test');
    expect(api.submissions, isEmpty);
    await press(tester, 'Chưa dùng được micro · Luyện từ này sau');
    await press(tester, 'Bắt đầu trắc nghiệm · tối đa 15 câu');
    for (final stage in ['vocab_test', 'grammar_test', 'integration']) {
      expect(find.text('Nhập câu trả lời cho $stage.'), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);
      await tester.enterText(find.byType(TextField), 'がくせい');
      await press(tester, 'Kiểm tra đáp án');
      expect(find.text('Chính xác'), findsOneWidget);
      await press(tester, 'Tiếp tục');
      if (stage == 'vocab_test') {
        expect(find.text('Cấu trúc: N + です'), findsOneWidget);
        await press(tester, 'Đã học xong • Tiếp tục');
      }
    }
    expect(find.text('Hoàn tất buổi học với kịch bản'), findsNothing);
    expect(find.text('Kết quả bài học'), findsOneWidget);
    expect(find.text('100%'), findsNWidgets(3));
    expect(find.text('Lần đầu: 80%'), findsNWidgets(3));
    expect(find.text('Quay về lộ trình học'), findsOneWidget);
    expect(find.text('Đã hoàn tất buổi học'), findsOneWidget);
    expect(api.submissions.length, 3);
    expect(api.submissions.every((b) => !b.containsKey('score')), isTrue);
  });

  testWidgets('Network retry preserves request id and answer', (tester) async {
    final api = FakeCurriculumApi()
      ..action = 'vocab_test'
      ..failOnce = true;
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'がくせい');
    await press(tester, 'Kiểm tra đáp án');
    expect(find.text('Gửi lại câu trả lời'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    await press(tester, 'Gửi lại câu trả lời');
    expect(api.submissions.length, 2);
    expect(api.submissions[0], api.submissions[1]);
    expect(find.text('Chính xác'), findsOneWidget);
  });

  testWidgets('Opening an existing unit resumes server grammar stage',
      (tester) async {
    final api = FakeCurriculumApi()..action = 'grammar_lesson';
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Ngữ pháp 1/1'), findsOneWidget);
    expect(find.text('Lật thẻ'), findsNothing);
  });
}
