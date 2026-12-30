import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/roleplay/screens/roleplay_history_screen.dart';
import 'package:flutter_test/flutter_test.dart';

const review = <String, dynamic>{
  'praise': 'Bạn chào rất tự nhiên.',
  'improvements': [
    {
      'original': 'コーヒーがください。',
      'better': 'コーヒーをください。',
      'translation': 'Cho tôi cà phê.',
      'explanation': 'Dùng を trước ください.',
    },
  ],
  'next_step': 'Luyện gọi món với を.',
};

class _Service extends RoleplayService {
  final List<dynamic> answers;
  final Map<String, dynamic>? saved;
  final int turns;
  int asked = 0;

  _Service({this.answers = const [], this.saved, this.turns = 1})
      : super(getIdToken: () async => 'token');

  @override
  Future<Map<String, dynamic>> getChatHistoryDetail(int sessionId) async => {
        'mode': 'keigo',
        'review': saved,
        'messages': [
          for (var turn = 0; turn < turns; turn++) ...[
            {'role': 'user', 'content': 'コーヒーがください。'},
            {'role': 'assistant', 'content': 'かしこまりました。'},
          ],
        ],
      };

  @override
  Future<Map<String, dynamic>> reviewSession(int sessionId) async {
    final answer = answers[asked++];
    if (answer is Exception) throw answer;
    return answer;
  }
}

void main() {
  Future<void> open(
    WidgetTester tester,
    _Service service, {
    bool summary = true,
    Size size = const Size(360, 800),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: RoleplayHistoryDetailScreen(
        sessionId: 1,
        fallbackTitle: 'Quán cà phê',
        showSummary: summary,
        reviewWords: const [
          ('水', 'みず', 'nước'),
          ('茶', 'ちゃ', 'trà'),
          ('店', 'みせ', 'quán'),
          ('紅茶', 'こうちゃ', 'hồng trà'),
        ],
        roleplayService: service,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('A finished chat is reviewed once, even after scrolling away',
      (tester) async {
    final service = _Service(answers: [review]);
    await open(tester, service, size: const Size(360, 560));
    expect(find.text('Bạn chào rất tự nhiên.'), findsOneWidget);
    expect(find.text('Luyện gọi món với を.'), findsOneWidget);
    expect(find.text('コーヒーをください。'), findsOneWidget);
    expect(find.text('Nghĩa: Cho tôi cà phê.\nDùng を trước ください.'),
        findsOneWidget);

    final list = find.byType(ListView);
    await tester.drag(list, const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chào rất tự nhiên.'), findsOneWidget);
    expect(service.asked, 1);
  });

  testWidgets('A saved review is shown without asking again', (tester) async {
    for (final summary in [true, false]) {
      final service = _Service(saved: review);
      await tester.pumpWidget(const SizedBox());
      await open(tester, service, summary: summary);
      expect(find.text('Bạn chào rất tự nhiên.'), findsOneWidget);
      expect(service.asked, 0);
    }
  });

  testWidgets('Nothing is asked for an empty chat or an old one',
      (tester) async {
    final empty = _Service(turns: 0);
    await open(tester, empty);
    expect(find.text('Nhận xét buổi chat'), findsNothing);

    final old = _Service();
    await tester.pumpWidget(const SizedBox());
    await open(tester, old, summary: false);
    expect((empty.asked, old.asked), (0, 0));
  });

  testWidgets('A failure can be retried; a used-up limit is explained',
      (tester) async {
    await open(tester,
        _Service(answers: [RoleplayRequestException(503), review]));
    expect(find.text('Chưa nhận xét được buổi chat này.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chào rất tự nhiên.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      _Service(answers: [
        RoleplayRequestException(429, limitMessage: 'Bạn đã dùng hết lượt.'),
      ]),
    );
    expect(find.text('Bạn đã dùng hết lượt.'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
  });

  testWidgets('It fits small and wide screens, light and dark',
      (tester) async {
    for (final size in const [Size(320, 560), Size(1280, 800)]) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, _Service(answers: [review]),
            size: size, brightness: brightness);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
