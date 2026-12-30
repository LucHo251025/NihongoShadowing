import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/pronunciation_profile_screen.dart';
import 'package:flutter_application_1/features/shadowing/services/pronunciation_api.dart';
import 'package:flutter_test/flutter_test.dart';

PronunciationProfile profile({
  Map<int, int> scores = const {5: 60, 7: 86},
  List<Map<String, dynamic>> words = const [],
}) =>
    PronunciationProfile.fromJson({
      'attempts': scores.length * 3,
      'weeks': [
        for (var week = 0; week < 8; week++)
          {
            'start': DateTime.utc(2026, 11, 9 + week * 7)
                .toIso8601String()
                .substring(0, 10),
            'accuracy': scores[week],
            'attempts': scores.containsKey(week) ? 3 : 0,
          },
      ],
      'words': words,
    });

const school = {
  'word': '学校',
  'reading': 'がっこう',
  'times': 3,
  'sentence': '学校へ行きます。',
  'translation': 'Tôi đến trường.',
  'segment_id': 7,
};

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<PronunciationProfile> Function() loader, {
    Size size = const Size(360, 800),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: PronunciationProfileScreen(
        loader: loader,
        practiceBuilder: (id) => Scaffold(
          appBar: AppBar(),
          body: Text('Luyện câu $id'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('A word is practised in its sentence, then the list reloads',
      (tester) async {
    var loads = 0;
    await open(tester, () async {
      loads++;
      return profile(words: loads == 1 ? [school] : []);
    });
    expect(find.text('学校'), findsOneWidget);
    expect(find.text('がっこう'), findsOneWidget);
    expect(find.text('Sai 3 lần'), findsOneWidget);
    expect(find.textContaining('Tăng 26 điểm'), findsOneWidget);

    await tester.ensureVisible(find.text('Luyện lại câu này'));
    await tester.tap(find.text('Luyện lại câu này'));
    await tester.pumpAndSettle();
    expect(find.text('Luyện câu 7'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.text('学校'), findsNothing);
    expect(find.textContaining('không còn từ sai'), findsOneWidget);
  });

  testWidgets('A week shows its score when tapped', (tester) async {
    await open(tester, () async => profile());
    await tester.tap(find.byTooltip('Tuần từ 14/12: đúng 60%, 3 lần đọc'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Tuần từ 14/12: đúng 60%, 3 lần đọc'), findsOneWidget);
    expect(find.byTooltip('Tuần từ 21/12: chưa luyện'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('A word whose sentence is gone has no practice button',
      (tester) async {
    await open(
      tester,
      () async => profile(words: [
        {...school, 'segment_id': null, 'translation': null},
      ]),
    );
    expect(find.text('学校'), findsOneWidget);
    expect(find.text('Luyện lại câu này'), findsNothing);
  });

  testWidgets('A new learner and a lost connection get a clear message',
      (tester) async {
    await open(tester, () async => profile(scores: {}));
    expect(find.text('Chưa có lần đọc nào'), findsOneWidget);

    var online = false;
    await tester.pumpWidget(const SizedBox());
    await open(tester, () async {
      if (!online) throw StateError('offline');
      return profile();
    });
    expect(find.text('Chưa tải được hồ sơ phát âm'), findsOneWidget);
    online = true;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Độ chính xác theo tuần'), findsOneWidget);
  });

  testWidgets('It fits small and wide screens, light and dark',
      (tester) async {
    for (final size in const [Size(320, 560), Size(1280, 800)]) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(const SizedBox());
        await open(
          tester,
          () async => profile(scores: {
            for (var week = 0; week < 8; week++) week: 100
          }, words: [school, school]),
          size: size,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}
