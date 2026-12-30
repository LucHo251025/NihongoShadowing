import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/curriculum/presentation/daily_review_screen.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';
import 'package:flutter_application_1/features/curriculum/services/daily_review_api.dart';
import 'package:flutter_test/flutter_test.dart';

ReviewQuestion _question(int i) => ReviewQuestion(
      unitId: 'unit-$i',
      unitTitle: 'Bài $i',
      question: {
        'exercise_id': 'q$i',
        'type': 'multiple_choice_cloze',
        'prompt': 'Chọn từ đúng',
        'sentence_ja': 'これは（　）です。',
        'options': [
          {'id': 'a', 'text': 'ほん$i'},
          {'id': 'b', 'text': 'かさ$i'},
        ],
      },
    );

class _FakeApi extends DailyReviewApi {
  _FakeApi(this.reviews) : super('learner');

  final List<DailyReview> reviews;
  final sent = <(String, Map<String, dynamic>)>[];
  final failures = <Object>[];

  @override
  Future<DailyReview> load({int limit = 20}) async => reviews.removeAt(0);

  @override
  Future<Map<String, dynamic>> answer(
      String unitId, Map<String, dynamic> body) async {
    sent.add((unitId, body));
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final number = '${body['exercise_id']}'.substring(1);
    return {
      'correct': body['answer'] == 'a',
      'answer_display': 'かさ$number',
      'accepted_answers': ['ほん$number'],
      'explanation_vi': 'Giải thích $number',
      'stage_result': null,
    };
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> open(WidgetTester tester, _FakeApi api,
      {Size size = const Size(412, 915), double textScale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: DailyReviewScreen(key: UniqueKey(), api: api),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('A round goes through every lesson and lists what was missed',
      (tester) async {
    for (final (size, scale) in const [
      (Size(320, 568), 1.5),
      (Size(412, 915), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      final api = _FakeApi([
        DailyReview(total: 5, questions: [_question(1), _question(2)]),
        DailyReview(total: 3, questions: [_question(3)]),
      ]);
      await open(tester, api, size: size, textScale: scale);
      expect(find.text('Câu 1/2'), findsOneWidget);
      expect(find.text('Bài 1'), findsOneWidget);
      await _tap(tester, 'ほん1');
      await _tap(tester, 'Kiểm tra đáp án');
      expect(find.text('Chính xác'), findsOneWidget);
      expect(find.text('Giải thích 1'), findsOneWidget);
      await _tap(tester, 'Câu tiếp theo');
      await _tap(tester, 'かさ2');
      await _tap(tester, 'Kiểm tra đáp án');
      expect(find.text('Bạn đã chọn: かさ2'), findsOneWidget);
      await _tap(tester, 'Xem kết quả');
      expect(find.text('Bạn trả lời đúng 1/2 câu.'), findsOneWidget);
      expect(find.text('・ほん2'), findsOneWidget);
      expect([for (final (unit, _) in api.sent) unit], ['unit-1', 'unit-2']);

      await _tap(tester, 'Ôn tiếp 3 câu còn lại');
      expect(find.text('Câu 1/1'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('A failed answer is sent again with the same request',
      (tester) async {
    final api = _FakeApi([
      DailyReview(total: 1, questions: [_question(1)]),
    ])
      ..failures.add(Exception('offline'));
    await open(tester, api);
    await _tap(tester, 'ほん1');
    await _tap(tester, 'Kiểm tra đáp án');
    expect(find.textContaining('Không kết nối được'), findsOneWidget);
    await _tap(tester, 'Gửi lại câu trả lời');
    expect(find.text('Chính xác'), findsOneWidget);
    expect(api.sent.last.$2, api.sent.first.$2);
  });

  testWidgets('A question answered elsewhere is skipped', (tester) async {
    final api = _FakeApi([
      DailyReview(total: 2, questions: [_question(1), _question(2)]),
    ])
      ..failures.add(const CurriculumApiException(409, 'Đã ôn'));
    await open(tester, api);
    await _tap(tester, 'ほん1');
    await _tap(tester, 'Kiểm tra đáp án');
    expect(find.text('Câu 2/2'), findsOneWidget);
    await _tap(tester, 'ほん2');
    await _tap(tester, 'Kiểm tra đáp án');
    await _tap(tester, 'Xem kết quả');
    expect(find.text('Bạn trả lời đúng 1/1 câu.'), findsOneWidget);
  });

  testWidgets('Nothing due says when to come back', (tester) async {
    await open(tester,
        _FakeApi([DailyReview(total: 0, nextDueAt: DateTime(2027, 1, 5))]));
    expect(find.text('Lần ôn tiếp theo: 5/1.'), findsOneWidget);
  });
}
