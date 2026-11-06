import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/curriculum_screen.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';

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
        'state': {},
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
      _ => 'shadowing_handoff'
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

Future<void> press(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'Learner completes cards, both tests, integration and script handoff',
      (tester) async {
    final api = FakeCurriculumApi();
    await tester.pumpWidget(MaterialApp(home: CurriculumScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('学生'), findsOneWidget);
    expect(find.text('がくせい'), findsNothing);
    await press(tester, 'Lật thẻ');
    expect(find.text('がくせい'), findsOneWidget);
    await press(tester, 'Tôi đọc được kana · Sang kiểm tra');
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
    expect(find.textContaining('Audio chưa sẵn sàng'), findsOneWidget);
    await press(tester, 'Hoàn tất buổi học với kịch bản');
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
