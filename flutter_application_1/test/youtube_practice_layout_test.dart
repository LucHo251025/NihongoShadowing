import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const player = Key('player');
  const transcript = Key('transcript');
  const playback = Key('playback');

  const action = Key('action');

  Widget panel(Key key, bool scrollable) => scrollable
      ? ListView(primary: false, children: [SizedBox(key: key, height: 1200)])
      : SizedBox(key: key, height: 1200);

  Future<void> pumpLayout(WidgetTester tester, Size size,
      {bool playerHasFixedSize = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: YoutubePracticeLayout(
          header: const SizedBox(height: 56),
          player: playerHasFixedSize
              ? const ColoredBox(key: player, color: Colors.black)
              : const Text('Lỗi video', key: player),
          playerHasFixedSize: playerHasFixedSize,
          playback: const SizedBox(key: playback, height: 56),
          controls: const SizedBox(height: 60),
          action: const SizedBox(key: action, height: 52),
          transcript: (_, scrollable) => panel(transcript, scrollable),
        ),
      ),
    ));
    expect(tester.takeException(), isNull, reason: '$size');
  }

  testWidgets('The video never scrolls above the page', (tester) async {
    for (final size in const [
      Size(320, 350),
      Size(360, 560),
      Size(800, 320),
      Size(600, 280),
      Size(450, 264),
      Size(730, 1080),
      Size(1200, 800),
    ]) {
      await pumpLayout(tester, size);
      final before = tester.getRect(find.byKey(player));
      expect(before.height, greaterThanOrEqualTo(200), reason: '$size');

      await tester.dragFrom(
          Offset(size.width - 10, size.height - 10), const Offset(0, -900));
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byKey(player));
      expect(after.top, greaterThanOrEqualTo(0), reason: '$size');
      expect(after.size, before.size, reason: '$size');
      final bar = tester.getRect(find.byKey(playback));
      expect(bar.top, greaterThanOrEqualTo(after.bottom), reason: '$size');
      expect(bar.bottom, lessThanOrEqualTo(size.height), reason: '$size');
    }
  });

  testWidgets('Sideways, the video stays beside the scrolling panel',
      (tester) async {
    await pumpLayout(tester, const Size(800, 320));
    expect(tester.getTopLeft(find.byKey(player)), Offset.zero);
    expect(tester.getTopLeft(find.byKey(transcript)).dx,
        greaterThan(tester.getTopRight(find.byKey(player)).dx));
  });

  testWidgets('The next step stays in reach when there is room',
      (tester) async {
    for (final size in const [
      Size(360, 560),
      Size(730, 1080),
      Size(1200, 800),
    ]) {
      await pumpLayout(tester, size);
      expect(tester.getRect(find.byKey(action)).bottom,
          lessThanOrEqualTo(size.height),
          reason: '$size');
    }
  });

  testWidgets('A video error keeps its own height', (tester) async {
    for (final size in const [
      Size(360, 560),
      Size(800, 320),
      Size(1200, 800)
    ]) {
      await pumpLayout(tester, size, playerHasFixedSize: false);
      expect(tester.getSize(find.byKey(player)).height, lessThan(100));
    }
  });
}
