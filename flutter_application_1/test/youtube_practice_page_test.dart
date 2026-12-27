import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_playback_bar.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_card.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_clip.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_controller.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_layout.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_range.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late YoutubeDemoLesson lesson;
  late YoutubePracticeController practice;
  late ValueNotifier<double> position;
  final active = ValueNotifier<YoutubePracticeSentence?>(null);
  var picked = '';

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    lesson = await YoutubeDemoLesson.load();
    practice = YoutubePracticeController(
      seek: (_) async {},
      readPosition: () async => 0,
      play: () async {},
      pause: () async {},
      onPlaybackError: () {},
      restDuration: Duration.zero,
    );
    position = ValueNotifier(0);
    picked = '';
  });

  Future<void> pumpPage(WidgetTester tester, Size size,
      {double textScale = 1,
      bool subtitles = true,
      bool choosing = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final range = lesson.range;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: YoutubePracticeLayout(
            header: const SizedBox.shrink(),
            player: const ColoredBox(color: Colors.black),
            playerHasFixedSize: true,
            playback: YoutubePlaybackBar(
              practice: practice,
              playing: false,
              canPlay: true,
              onTogglePlayback: () {},
              onSeek: (_) {},
              playbackRate: 1.25,
              availableRates: const [1, 1.25],
              onChangeRate: (_) {},
            ),
            controls: choosing
                ? YoutubePracticeRangePicker(
                    duration: 600,
                    range: range,
                    onChanged: (_) {},
                    onConfirm: () {},
                  )
                : YoutubePracticeClip(
                    range: range,
                    position: position,
                    practice: practice,
                    onEdit: () => picked = 'edit',
                  ),
            action: FilledButton(onPressed: () {}, child: const Text('Check')),
            transcript: (_, scrollable) => YoutubePracticeTranscript(
              range: range,
              sentences: subtitles ? lesson.sentences : null,
              activeSentence: active,
              practice: practice,
              scrollable: scrollable,
              hasPlayerError: false,
              onLookup: (_) {},
              subtitleMenu: () => [
                youtubeMenuHeading('Phụ đề'),
                PopupMenuItem(
                  value: () => picked = 'file',
                  child: const Text('Tải file SRT/VTT lên'),
                ),
              ],
              subtitleStatus: const Text('Đã lưu.'),
              subtitleSource: const Text('Tạo phụ đề'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Everything fits on every screen and text size', (tester) async {
    for (final size in const [
      Size(292, 430),
      Size(320, 560),
      Size(362, 640),
      Size(402, 760),
      Size(568, 270),
      Size(812, 300),
      Size(740, 900),
      Size(800, 620),
      Size(990, 700),
      Size(1320, 900),
    ]) {
      for (final textScale in [1.0, 1.3, 2.0]) {
        for (final choosing in [false, true]) {
          practice.setLoop(choosing);
          practice.setRepeatLimit(null);
          await pumpPage(tester, size,
              textScale: textScale, choosing: choosing, subtitles: !choosing);
          expect(tester.takeException(), isNull,
              reason: '$size x$textScale choosing: $choosing');
        }
      }
    }
  });

  testWidgets('A narrow bar still opens both menus', (tester) async {
    await pumpPage(tester, const Size(320, 560));
    expect(find.text('Tốc độ 1.25×'), findsNothing);
    await tester.tap(find.byIcon(Icons.repeat));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 lượt'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(practice.loop, isTrue);
  });

  testWidgets('A narrow transcript hides the translation from its menu',
      (tester) async {
    await pumpPage(tester, const Size(1320, 900));
    expect(find.text('Dịch'), findsOneWidget);
    await pumpPage(tester, const Size(362, 640));
    expect(find.text('Dịch'), findsNothing);
    final meaning = lesson.sentences.first.meaning;
    expect(find.text(meaning), findsOneWidget);
    await tester.ensureVisible(find.text('Chữ Nhật'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chữ Nhật'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bản dịch tiếng Việt'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text(meaning), findsNothing);
  });

  testWidgets('Subtitle actions and the clip button run', (tester) async {
    await pumpPage(tester, const Size(1320, 900));
    await tester.tap(find.byTooltip('Phụ đề'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tải file SRT/VTT lên'));
    await tester.pumpAndSettle();
    expect(picked, 'file');
    await tester.tap(find.text('Đổi đoạn'));
    expect(picked, 'edit');
  });

  testWidgets('A clip without subtitles offers to create them', (tester) async {
    await pumpPage(tester, const Size(402, 760), subtitles: false);
    expect(find.text('Đoạn này chưa có phụ đề.'), findsOneWidget);
    expect(find.text('Tạo phụ đề'), findsOneWidget);
  });

  testWidgets('The clip shows how much was played', (tester) async {
    await pumpPage(tester, const Size(1320, 900));
    double value() => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;
    expect(value(), 0);
    position.value = (lesson.range.start + lesson.range.end) / 2;
    await tester.pump();
    expect(value(), closeTo(.5, .001));
  });

  test('writes the clip length in words', () {
    expect(formatPracticeLength(20.01), '20 giây');
    expect(formatPracticeLength(120), '2 phút');
    expect(formatPracticeLength(95), '1 phút 35 giây');
  });
}
