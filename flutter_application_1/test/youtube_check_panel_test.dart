import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_api.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_panel.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_take.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lesson = YoutubeDemoLesson.fromJson({
    'video_id': 'abcdefghijk',
    'range': {'start_ms': 56000, 'end_ms': 76000},
    'cues': [
      for (var i = 0; i < 10; i++)
        {
          'start_ms': 56000 + i * 2000,
          'end_ms': 58000 + i * 2000,
          'text_ja': '朝ごはんはいつも何を食べますか？$i',
          'translation_vi': 'Bữa sáng bạn thường ăn gì vậy? $i',
        },
    ],
  });
  const YoutubeCheckResult scored = (
    score: 82,
    recognized: '朝ごはんは何を食べますか',
    marks: (
      reference: [
        (text: '朝ごはんは', correct: true),
        (text: 'いつも', correct: false),
        (text: '何を食べますか？', correct: true),
      ],
      recognized: [(text: '朝ごはんは何を食べますか', correct: true)],
    ),
    error: null,
  );
  const YoutubeCheckResult failed = (
    score: null,
    recognized: null,
    marks: null,
    error: 'Không nghe thấy giọng đọc.',
  );

  late ValueNotifier<double?> position;
  late List<String> taps;
  final videoKey = GlobalKey();

  Future<void> show(
    WidgetTester tester,
    YoutubeCheckStage stage, {
    Size size = const Size(1280, 800),
    YoutubeCheckResult? result,
    bool canScore = true,
    bool listening = false,
    String? error,
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQueryData(
              size: size, textScaler: TextScaler.linear(textScale)),
          child: YoutubeCheckPanel(
            video: ColoredBox(key: videoKey, color: Colors.black),
            range: lesson.range,
            sentences: lesson.sentences,
            stage: stage,
            position: position,
            levels: ValueNotifier(List.filled(YoutubeCheckPanel.barCount, .5)),
            ready: true,
            canScore: canScore,
            listening: listening,
            result: result,
            error: error,
            onStart: () => taps.add('start'),
            onStop: () => taps.add('stop'),
            onListen: () => taps.add('listen'),
            onScore: () => taps.add('score'),
            onClose: () => taps.add('close'),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
  }

  setUp(() {
    position = ValueNotifier(null);
    taps = [];
  });

  testWidgets('every stage fits every screen', (tester) async {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.3),
      (Size(430, 900), 1.0),
      (Size(640, 360), 1.0),
      (Size(800, 360), 1.0),
      (Size(768, 1024), 1.3),
      (Size(1280, 800), 1.0),
    ]) {
      for (final stage in YoutubeCheckStage.values) {
        for (final (result, canScore, error) in [
          (null, true, null),
          (scored, true, null),
          (failed, true, 'Không nghe lại được bản thu. Hãy thử lại.'),
          (null, false, null),
        ]) {
          await show(tester, stage,
              size: size,
              textScale: scale,
              result: result,
              canScore: canScore,
              error: error);
          expect(tester.takeException(), isNull,
              reason: '$size $scale $stage ${result?.score} $canScore');
        }
      }
    }
  });

  testWidgets('the sentence being spoken stands out while recording',
      (tester) async {
    await show(tester, YoutubeCheckStage.recording);
    Color? colorOf(int index) =>
        tester.widget<Text>(find.text('朝ごはんはいつも何を食べますか？$index')).style?.color;
    expect(colorOf(0), isNull);
    position.value = 74.5;
    await tester.pumpAndSettle();
    expect(colorOf(9), isNotNull);
    expect(find.text('朝ごはんはいつも何を食べますか？9').hitTestable(), findsOneWidget);
    expect(find.textContaining('/ 00:20'), findsOneWidget);
    await tester.tap(find.byTooltip('Dừng thu'));
    expect(taps, ['stop']);
  });

  testWidgets('an early stop is scored only when asked', (tester) async {
    await show(tester, YoutubeCheckStage.recording);
    position.value = 74.5;
    await tester.pumpAndSettle();
    await show(tester, YoutubeCheckStage.recorded);
    expect(find.textContaining('dừng trước khi hết đoạn').hitTestable(),
        findsOneWidget);
    await tester.tap(find.text('Chấm luôn'));
    await tester.tap(find.text('Nghe lại'));
    await tester.tap(find.text('Thu lại'));
    expect(taps, ['score', 'listen', 'start']);
  });

  testWidgets('shows the score, or why there is none', (tester) async {
    await show(tester, YoutubeCheckStage.recorded, result: scored);
    expect(find.textContaining('82'), findsOneWidget);
    expect(find.text('Khá tốt!'), findsOneWidget);
    expect(find.text('Chấm luôn'), findsNothing);

    await show(tester, YoutubeCheckStage.recorded, result: failed);
    expect(find.text('Không nghe thấy giọng đọc.'), findsOneWidget);
    expect(find.text('Thử chấm lại'), findsOneWidget);
  });

  testWidgets('turning the phone keeps the same video', (tester) async {
    await show(tester, YoutubeCheckStage.recording, size: const Size(430, 900));
    final before = tester.element(find.byKey(videoKey));
    Element flexOf() => tester.element(find
        .ancestor(of: find.byKey(videoKey), matching: find.byType(ClipRRect))
        .first);
    final clip = flexOf();
    await show(tester, YoutubeCheckStage.recording, size: const Size(900, 430));
    expect(tester.element(find.byKey(videoKey)), same(before));
    expect(flexOf(), same(clip));
    await show(tester, YoutubeCheckStage.scoring, size: const Size(900, 430));
    expect(flexOf(), same(clip));
  });

  test('the level rises with the voice', () {
    Uint8List tone(int peak) {
      final data = ByteData(400);
      for (var i = 0; i < 200; i++) {
        data.setInt16(i * 2, i.isEven ? peak : -peak, Endian.little);
      }
      return data.buffer.asUint8List();
    }

    expect(microphoneLevel(Uint8List(0)), 0);
    expect(microphoneLevel(Uint8List(400)), 0);
    expect(microphoneLevel(tone(1000)), lessThan(microphoneLevel(tone(5000))));
    expect(microphoneLevel(tone(32000)), 1);
    // Chunks can start at an odd offset of a larger buffer.
    final shifted = Uint8List(401)..setRange(1, 401, tone(5000));
    expect(microphoneLevel(Uint8List.sublistView(shifted, 1)),
        microphoneLevel(tone(5000)));
  });
}
