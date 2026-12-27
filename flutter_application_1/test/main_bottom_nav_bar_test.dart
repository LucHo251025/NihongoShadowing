import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_bottom_nav_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester, int index,
      {double textScale = 1, ValueChanged<int>? onTap}) {
    return tester.pumpWidget(MaterialApp(
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          bottomNavigationBar:
              MainBottomNavBar(currentIndex: index, onTap: onTap ?? (_) {}),
        ),
      ),
    ));
  }

  testWidgets('Every item stays inside the bar, also while pressed',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (width, textScale) in const [
      (320.0, 1.0),
      (320.0, 2.0),
      (390.0, 1.0),
      (740.0, 1.0),
    ]) {
      tester.view.physicalSize = Size(width, 700);
      for (var index = 0; index < 5; index++) {
        await pumpBar(tester, index, textScale: textScale);
        final reason = 'width $width, text x$textScale, item $index';
        final item = find.byType(InkWell).at(index);
        final press = await tester.startGesture(tester.getCenter(item));
        await tester.pump(const Duration(milliseconds: 300));

        final bar = RRect.fromRectAndRadius(
            tester.getRect(find.byType(BackdropFilter)),
            const Radius.circular(24));
        final cell = tester.getRect(item);
        // The cell's own corners are round, so test where its curve ends.
        for (final point in [
          cell.topLeft + const Offset(5.3, 5.3),
          cell.topRight + const Offset(-5.3, 5.3),
          cell.bottomLeft + const Offset(5.3, -5.3),
          cell.bottomRight + const Offset(-5.3, -5.3),
        ]) {
          expect(bar.contains(point), isTrue, reason: '$reason at $point');
        }
        final label = find.descendant(of: item, matching: find.byType(Text));
        final text = tester.getRect(label);
        expect(cell.expandToInclude(text), cell, reason: reason);
        expect(tester.takeException(), isNull, reason: reason);
        await press.up();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('Tapping an item reports its index', (tester) async {
    final taps = <int>[];
    await pumpBar(tester, 0, onTap: taps.add);
    for (final label in ['Trang chủ', 'Lộ trình', 'Shadowing', 'Chat', 'Hồ sơ']) {
      await tester.tap(find.text(label));
    }
    expect(taps, [0, 1, 2, 3, 4]);
  });
}
