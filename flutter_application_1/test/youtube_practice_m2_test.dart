import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/presentation/components/furigana_text.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_controller.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_playback_bar.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> choose(WidgetTester tester, String menu, String item) async {
    await tester.tap(find.text(menu));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(item).last);
    // The menu row takes the tap, not its text.
    await tester.tap(find.text(item).last, warnIfMissed: false);
    await tester.pumpAndSettle();
  }

  late YoutubeDemoLesson lesson;
  late List<String> commands;
  const rest = Duration(seconds: 2);

  setUp(() async {
    lesson = await YoutubeDemoLesson.load();
    commands = [];
  });

  YoutubePracticeController createPractice() {
    final practice = YoutubePracticeController(
      seek: (position) async => commands.add('seek $position'),
      readPosition: () async => 0,
      play: () async => commands.add('play'),
      pause: () async => commands.add('pause'),
      onPlaybackError: () => fail('Unexpected playback error'),
      restDuration: rest,
    )..setRepeatLimit(YoutubePlaybackBar.repeatLimits.first);
    addTearDown(practice.dispose);
    return practice;
  }

  test('reads annotated cues and resolves shared boundaries in the clip', () {
    final first = lesson.sentences.first;
    final second = lesson.sentences[1];
    expect(first.kana, 'で、みっつのうちふたつはしんじつです。');
    expect(first.furiganaHtml, contains('<ruby>真実<rt>しんじつ</rt></ruby>'));
    expect(lesson.sentences.every((sentence) => sentence.meaning.isNotEmpty),
        isTrue);
    expect(lesson.history.every((entry) => entry.score == null), isTrue);
    expect(lesson.sentenceAt(first.startTime, lesson.range), same(first));
    expect(lesson.sentenceAt(first.endTime, lesson.range), same(second));
    expect(lesson.sentenceAt(lesson.range.end, lesson.range), isNull);
    final clipped = (start: first.startTime + 1, end: lesson.range.end);
    expect(lesson.sentenceAt(clipped.start, clipped), isNull);
  });

  testWidgets('switches transcript display, highlights and seeks to a cue',
      (tester) async {
    final practice = createPractice();
    final active = ValueNotifier<YoutubePracticeSentence?>(null);
    addTearDown(active.dispose);
    final first = lesson.sentences.first;
    final second = lesson.sentences[1];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: YoutubePracticeTranscript(
          range: lesson.range,
          sentences: lesson.sentences,
          activeSentence: active,
          practice: practice,
          scrollable: true,
          hasPlayerError: false,
        ),
      ),
    ));

    expect(find.text(first.kanji), findsOneWidget);
    expect(find.text(first.meaning), findsOneWidget);
    await choose(tester, 'Chữ Nhật', 'Furigana');
    expect(find.byType(FuriganaText), findsWidgets);
    expect(find.text('しんじつ'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('で、')).dx,
      closeTo(tester.getTopLeft(find.text(first.meaning)).dx, 1),
    );
    expect(
      tester.getTopRight(find.text('三')).dx,
      closeTo(tester.getTopLeft(find.text('つのうち')).dx, 1),
    );

    await tester.tap(find.text('Dịch'));
    await tester.pump();
    expect(find.text(first.meaning), findsNothing);
    expect(find.text('しんじつ'), findsOneWidget);
    await choose(tester, 'Furigana', 'Chỉ kana');
    expect(find.text(first.kana!), findsOneWidget);
    expect(find.byType(FuriganaText), findsNothing);

    active.value = first;
    await tester.pump();
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, first.kana!))
            .selected,
        isTrue);
    active.value = second;
    await tester.pump();
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, first.kana!))
            .selected,
        isFalse);
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, second.kana!))
            .selected,
        isTrue);
    await tester.tap(find.text(second.kana!));
    await tester.pump();
    expect(commands, ['seek ${second.startTime}', 'play']);
  });

  Widget bar(YoutubePracticeController practice,
          {List<double> rates = const [1], ValueChanged<double>? onRate}) =>
      MaterialApp(
        home: Scaffold(
          body: YoutubePlaybackBar(
            practice: practice,
            playing: false,
            canPlay: true,
            onTogglePlayback: () {},
            onSeek: (_) {},
            playbackRate: 1,
            availableRates: rates,
            onChangeRate: onRate ?? (_) {},
          ),
        ),
      );

  testWidgets('offers the practice speeds and stops after three plays',
      (tester) async {
    final practice = createPractice();
    final rates = <double>[];
    await tester.pumpWidget(
        bar(practice, rates: const [0.5, 1, 1.5, 2], onRate: rates.add));

    await tester.tap(find.text('Tốc độ 1×'));
    await tester.pumpAndSettle();
    for (final label in ['0.25×', '0.5×', '0.75×', '1×', '1.25×', '1.5×']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('2×'), findsNothing);
    await tester.tap(find.text('0.75×'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(rates, isEmpty);
    await tester.tap(find.text('1.5×'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(rates, [1.5]);

    await tester.tap(find.text('Lặp câu: Tắt'));
    await tester.pumpAndSettle();
    expect(find.text('Không nghỉ'), findsNothing);
    await tester.tap(find.text('3 lượt'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect((practice.loop, practice.repeatLimit), (true, 3));
    await choose(tester, 'Lặp câu: 3 lượt', '1.5 giây');
    const selectedRest = Duration(milliseconds: 1500);
    expect((practice.restBetweenLoops, practice.restDuration),
        (true, selectedRest));
    final sentence = lesson.sentences.first;
    practice.playSentence(sentence, lesson.range);
    await tester.pump();

    for (var play = 1; play <= 3; play++) {
      practice.onPosition(sentence.startTime, playing: true);
      practice.onPosition(sentence.endTime, playing: true);
      await tester.pump();
      expect(commands.where((command) => command == 'play'), hasLength(play));
      expect(practice.resting, play < 3);
      await tester.pump(selectedRest);
    }
    expect(commands.where((command) => command == 'play'), hasLength(3));
    expect(commands.last, 'pause');
  });

  testWidgets('continuous looping exceeds five plays and stops when disabled',
      (tester) async {
    final practice = createPractice();
    await tester.pumpWidget(bar(practice));
    await choose(tester, 'Lặp câu: Tắt', 'Liên tục');
    await choose(tester, 'Lặp câu: Liên tục', '2 giây');
    final sentence = lesson.sentences.first;
    practice.playSentence(sentence, lesson.range);
    await tester.pump();

    for (var play = 1; play <= 6; play++) {
      practice.onPosition(sentence.startTime, playing: true);
      practice.onPosition(sentence.endTime, playing: true);
      await tester.pump();
      expect(practice.resting, isTrue);
      if (play < 6) await tester.pump(rest);
    }
    practice.setLoop(false);
    await tester.pump(rest);
    expect(commands.where((command) => command == 'play'), hasLength(6));
    expect(practice.resting, isFalse);
    expect(find.text('Lặp câu: Tắt'), findsOneWidget);
  });
}
