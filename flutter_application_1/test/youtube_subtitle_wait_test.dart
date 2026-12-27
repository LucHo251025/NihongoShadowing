import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_range.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_subtitle_wait.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new video starts with a short clip', () {
    expect(defaultYoutubePracticeRange(1805), (start: 0.0, end: 120.0));
    expect(defaultYoutubePracticeRange(45), (start: 0.0, end: 45.0));
  });

  testWidgets('the wait counts seconds and says when it is unusually long',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: YoutubeSubtitleWait(message: 'Đang tạo…')),
    ));
    expect(find.textContaining('Đang tạo… 0 giây'), findsOneWidget);
    expect(find.textContaining('khoảng 10 giây'), findsOneWidget);

    await tester.pump(const Duration(seconds: 7));
    expect(find.textContaining('Đang tạo… 7 giây'), findsOneWidget);

    await tester.pump(const Duration(seconds: 38));
    expect(find.textContaining('Gemini đang bận'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
