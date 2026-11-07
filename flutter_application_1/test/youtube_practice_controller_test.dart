import 'dart:async';

import 'package:flutter_application_1/features/shadowing/models/shadowing_model.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_controller.dart';
import 'package:flutter_test/flutter_test.dart';

const clip = (start: 10.0, end: 30.0);

ShadowingSentenceModel sentence(double start, double end) =>
    ShadowingSentenceModel(
      kanji: '練習します。',
      furiganaHtml: '',
      romaji: '',
      hanViet: '',
      meaning: '',
      startTime: start,
      endTime: end,
    );

void main() {
  late List<String> calls;

  setUp(() => calls = []);

  YoutubePracticeController createController({
    Future<void> Function(double)? seek,
    Future<double> Function()? readPosition,
  }) =>
      YoutubePracticeController(
        seek: seek ?? (position) async => calls.add('seek $position'),
        readPosition: readPosition ?? () async => 0,
        play: () async => calls.add('play'),
        pause: () async => calls.add('pause'),
        onPlaybackError: () => calls.add('error'),
        restDuration: const Duration(seconds: 2),
      );

  testWidgets('plays from the sentence to the clip end with loop off',
      (tester) async {
    final controller = createController();
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(12, playing: true);
    controller.onPosition(15, playing: true);
    await tester.pump();
    expect(calls, ['seek 12.0', 'play']);

    controller.onPosition(30, playing: true);
    await tester.pump();
    expect(calls, ['seek 12.0', 'play', 'pause']);
  });

  testWidgets('ignores buffering and stale positions after seeking',
      (tester) async {
    final controller = createController()..setLoop(true);
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(16, playing: true);
    controller.onPosition(12, playing: true);
    controller.onPosition(15.1, playing: false);
    await tester.pump();
    expect(calls, ['seek 12.0', 'play']);

    controller.onPosition(15.1, playing: true);
    controller.onPosition(15.2, playing: true);
    await tester.pump();
    expect(calls, ['seek 12.0', 'play', 'seek 12.0', 'play']);
  });

  testWidgets('rapid selection plays only the latest sentence', (tester) async {
    final firstSeek = Completer<void>();
    final controller = createController(seek: (position) async {
      calls.add('seek $position');
      if (position == 12) await firstSeek.future;
    })
      ..setLoop(true);
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.playSentence(sentence(16, 19), clip);
    controller.playSentence(sentence(21, 24), clip);
    firstSeek.complete();
    await tester.pump();

    expect(calls, ['seek 12.0', 'seek 21.0', 'play']);
  });

  testWidgets('selecting a sentence supersedes a pending skip', (tester) async {
    final position = Completer<double>();
    final controller = createController(readPosition: () => position.future);
    addTearDown(controller.dispose);

    controller.skip(
      const Duration(seconds: 5),
      duration: clip.end,
      onError: () => calls.add('skip error'),
    );
    await tester.pump();
    controller.playSentence(sentence(21, 24), clip);
    position.complete(12);
    await tester.pump();

    expect(calls, ['seek 21.0', 'play']);
    expect(controller.sentence?.startTime, 21);
  });

  testWidgets('changing sentence during rest cancels the previous loop',
      (tester) async {
    final controller = createController()
      ..setLoop(true)
      ..setRestBetweenLoops(true);
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(12, playing: true);
    controller.onPosition(15, playing: true);
    await tester.pump();
    expect(controller.resting, isTrue);

    controller.playSentence(sentence(21, 24), clip);
    await tester.pump(const Duration(seconds: 3));
    expect(controller.resting, isFalse);
    expect(calls, ['seek 12.0', 'play', 'pause', 'seek 21.0', 'play']);
  });

  testWidgets('stopping to edit a range pauses and cancels the active loop',
      (tester) async {
    final controller = createController()..setLoop(true);
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(12, playing: true);

    controller.stopPlayback();
    controller.onPosition(15, playing: true);
    await tester.pump();

    expect(controller.hasSelection, isFalse);
    expect(calls, ['seek 12.0', 'play', 'pause']);
  });

  testWidgets('leaving during rest prevents the next seek', (tester) async {
    final controller = createController()
      ..setLoop(true)
      ..setRestBetweenLoops(true);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(12, playing: true);
    controller.onPosition(15, playing: true);
    await tester.pump();
    expect(controller.resting, isTrue);

    controller.dispose();
    await tester.pump(const Duration(seconds: 3));
    expect(calls, ['seek 12.0', 'play', 'pause']);
  });

  testWidgets('two plays stops at the end of the second play', (tester) async {
    final controller = createController()
      ..setLoop(true)
      ..setRepeatLimit(2)
      ..setRestBetweenLoops(true);
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    controller.onPosition(12, playing: true);
    controller.onPosition(15, playing: true);
    await tester.pump();
    expect(controller.resting, isTrue);

    await tester.pump(const Duration(seconds: 2));
    controller.onPosition(12, playing: true);
    controller.onPosition(15, playing: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(controller.resting, isFalse);
    expect(calls, ['seek 12.0', 'play', 'pause', 'seek 12.0', 'play', 'pause']);
  });

  testWidgets('reports a player command failure and clears the selection',
      (tester) async {
    final controller = createController(seek: (_) async {
      throw StateError('Player unavailable');
    });
    addTearDown(controller.dispose);

    controller.playSentence(sentence(12, 15), clip);
    await tester.pump();
    expect(controller.sentence, isNull);
    expect(calls, ['error']);
  });
}
