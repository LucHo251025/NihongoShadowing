import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/widgets/content_width.dart';
import 'package:flutter_application_1/features/roadmap/presentation/screens/flashcard_screen.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_summary_screen.dart';

const _flashcards = FlashcardScreen(
  topicId: 1,
  lessonId: 1,
  isReviewMode: true,
  reviewWords: [
    {'word': '本', 'reading': 'ほん', 'meaning': 'sách', 'level': 'N5'},
  ],
);
const _summary = ShadowingSummaryScreen(results: [
  SentenceResult(
      kanji: 'はじめまして', accuracy: 90, fluency: 80, prosody: 85, passed: true),
]);

void main() {
  for (final (name, screen) in [
    ('Flashcards', _flashcards),
    ('Shadowing summary', _summary),
  ]) {
    for (final (width, height, expected) in [
      (390.0, 844.0, 390.0),
      (1440.0, 900.0, ContentWidth.maxWidth),
    ]) {
      testWidgets('$name content is $expected wide at $width', (tester) async {
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pump(const Duration(seconds: 3));

        final content = tester.getRect(find
            .descendant(
                of: find.byType(ContentWidth), matching: find.byType(Column))
            .first);
        expect(content.center.dx, width / 2);
        expect(content.width, name == 'Shadowing summary' ? closeTo(expected, 48) : expected);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
