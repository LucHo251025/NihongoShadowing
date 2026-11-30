import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/roadmap/presentation/screens/flashcard_screen.dart';

void main() {
  testWidgets('tapping the flashcard flips between word and meaning',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: FlashcardScreen(
          topicId: 1,
          lessonId: 1,
          isReviewMode: true,
          reviewWords: [
            {
              'word': '学習',
              'reading': 'がくしゅう',
              'meaning': 'Học tập',
              'level': 'N3',
            },
          ],
        ),
      ),
    );

    await tester.tap(find.text('Chạm để xem nghĩa'));
    await tester.pumpAndSettle();
    expect(find.text('Học tập'), findsOneWidget);

    await tester.tap(find.text('Chạm để lật lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chạm để xem nghĩa'), findsOneWidget);
  });
}
