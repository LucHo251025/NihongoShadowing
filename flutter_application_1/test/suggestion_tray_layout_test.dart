import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/widgets/suggestion_tray.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const texts = ['ホットで。', 'アイスで。', 'おすすめは何ですか。'];

  Future<void> pumpTray(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SuggestionTray(
            suggestions: [
              for (final text in texts) (text: text, translation: 'Nghĩa'),
            ],
            open: true,
            onOpenChanged: (_) {},
            onSelect: (_) {},
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  }

  testWidgets('Suggestions sit side by side on a phone held sideways',
      (tester) async {
    for (final size in const [Size(640, 320), Size(740, 360), Size(914, 411)]) {
      await pumpTray(tester, size);
      final tops = [
        for (final text in texts)
          tester
              .getRect(find.ancestor(
                  of: find.text(text), matching: find.byType(InkWell)))
              .top
      ];
      expect(tops.toSet(), hasLength(1), reason: '$size');
      expect(find.byTooltip('Ẩn gợi ý'), findsOneWidget);
    }
  });

  testWidgets('Suggestions stay stacked on upright and large screens',
      (tester) async {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(820, 1180),
      Size(1440, 900),
    ]) {
      await pumpTray(tester, size);
      expect(tester.getTopLeft(find.text(texts[1])).dy,
          greaterThan(tester.getTopLeft(find.text(texts[0])).dy),
          reason: '$size');
      expect(find.text('Bạn có thể nói'), findsOneWidget);
    }
  });
}
