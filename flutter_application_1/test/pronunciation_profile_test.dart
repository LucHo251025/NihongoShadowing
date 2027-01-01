import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/pronunciation_profile_screen.dart';
import 'package:flutter_application_1/features/shadowing/services/pronunciation_api.dart';
import 'package:flutter_test/flutter_test.dart';

PronunciationProfile profile({
  Map<int, int> scores = const {5: 60, 7: 86},
  Map<int, int>? videos,
  List<Map<String, dynamic>> words = const [],
}) =>
    PronunciationProfile.fromJson({
      ..._series(scores),
      if (videos != null) 'youtube': _series(videos),
      'words': words,
    });

Map<String, dynamic> _series(Map<int, int> scores) => {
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
    };

const school = {
  'word': '学校',
  'reading': 'がっこう',
  'times': 3,
  'sentence': '学校へ行きます。',
  'translation': 'Tôi đến trường.',
  'segment_id': 7,
};

const station = {
  'word': '駅',
  'reading': 'えき',
  'times': 1,
  'sentence': '駅まで歩きます。',
  'translation': null,
  'segment_id': null,
  'video': {
    'attempt_id': 'a1',
    'video_id': '9FTKDAXKpKY',
    'title': 'Một video có cái tên rất dài để xem nó có bị tràn ra ngoài không',
    'start_ms': 24000,
    'end_ms': 36000,
    'transcript_id': 't1',
    'transcript_revision': 2,
  },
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
        videoBuilder: (video) => Scaffold(
          appBar: AppBar(),
          body: Text('Video ${video.videoId} ${video.attemptId} '
              '${video.range.start}-${video.range.end}'),
        ),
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

  testWidgets('A word from a video opens that part of the video',
      (tester) async {
    await open(tester, () async => profile(words: [station]));
    expect(find.textContaining('00:24–00:36'), findsOneWidget);
    await tester.ensureVisible(find.text('Mở lại đoạn video'));
    await tester.tap(find.text('Mở lại đoạn video'));
    await tester.pumpAndSettle();
    expect(find.text('Video 9FTKDAXKpKY a1 24.0-36.0'), findsOneWidget);
  });

  testWidgets('Shadowing and YouTube scores are shown one at a time',
      (tester) async {
    await open(tester,
        () async => profile(scores: {5: 60, 7: 86}, videos: {6: 90, 7: 70}));
    expect(find.textContaining('Bài Shadowing: 6 lần đọc'), findsOneWidget);
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Luyện YouTube: 6 lần đọc'), findsOneWidget);
    expect(find.textContaining('Giảm 20 điểm'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await open(tester, () async => profile(scores: {}, videos: {7: 70}));
    expect(find.textContaining('Luyện YouTube: 3 lần đọc'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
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
          }, videos: {
            7: 100
          }, words: [
            school,
            station
          ]),
          size: size,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}
