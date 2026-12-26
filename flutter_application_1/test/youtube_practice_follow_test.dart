import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_controller.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_layout.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lesson = YoutubeDemoLesson.fromJson({
    'video_id': 'test',
    'range': {'start_ms': 0, 'end_ms': 40000},
    'cues': [
      for (var i = 0; i < 40; i++)
        {
          'start_ms': i * 1000,
          'end_ms': (i + 1) * 1000,
          'text_ja': 'cue $i',
        },
    ],
  });
  const playback = Key('playback');

  Future<ValueNotifier<YoutubePracticeSentence?>> pumpPage(
      WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final practice = YoutubePracticeController(
      seek: (_) async {},
      readPosition: () async => 0,
      play: () async {},
      pause: () async {},
      onPlaybackError: () {},
      restDuration: Duration.zero,
    );
    addTearDown(practice.dispose);
    final active = ValueNotifier<YoutubePracticeSentence?>(null);
    addTearDown(active.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: YoutubePracticeLayout(
          header: const SizedBox(height: 56),
          player: const ColoredBox(color: Colors.black),
          playerHasFixedSize: true,
          playback: const SizedBox(key: playback, height: 56),
          controls: (_, __) => const SizedBox(height: 300),
          transcript: (_, scrollable) => YoutubePracticeTranscript(
            range: lesson.range,
            sentences: lesson.sentences,
            activeSentence: active,
            practice: practice,
            scrollable: scrollable,
            hasPlayerError: false,
          ),
        ),
      ),
    ));
    return active;
  }

  Future<void> speak(WidgetTester tester,
      ValueNotifier<YoutubePracticeSentence?> active, int index) async {
    // Playback reports no sentence in the pauses between them.
    active.value = null;
    active.value = lesson.sentences[index];
    await tester.pumpAndSettle();
  }

  testWidgets('The spoken sentence stays in view on every screen size',
      (tester) async {
    for (final size in const [
      Size(360, 640),
      Size(800, 320),
      Size(1200, 800),
    ]) {
      final active = await pumpPage(tester, size);
      await tester.ensureVisible(find.text('cue 0'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 40; i++) {
        await speak(tester, active, i);
        final cue = tester.getRect(find.text('cue $i'));
        final reason = '$size cue $i';
        expect(cue.bottom, lessThanOrEqualTo(size.height), reason: reason);
        final top = size == const Size(360, 640)
            ? tester.getRect(find.byKey(playback)).bottom
            : 0;
        expect(cue.top, greaterThanOrEqualTo(top), reason: reason);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('The page stays put while the learner is elsewhere',
      (tester) async {
    final active = await pumpPage(tester, const Size(360, 640));
    final position =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;

    // The list is still below the screen when playback starts.
    await speak(tester, active, 0);
    await speak(tester, active, 1);
    expect(position.pixels, 0);

    await tester.ensureVisible(find.text('cue 1'));
    await tester.pumpAndSettle();
    await speak(tester, active, 2);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await speak(tester, active, 3);
    expect(position.pixels, position.maxScrollExtent);
  });
}
