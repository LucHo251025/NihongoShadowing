import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_scenario_catalog.dart';
import 'package:flutter_application_1/features/roleplay/screens/scenario_selection_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Opening line follows the chosen politeness', () {
    final casual = roleplayScenarios.firstWhere((s) => s.id == 'casual').study;
    expect(casual.openingLine(reversed: false, mode: 'plain'), 'はじめまして！趣味は何？');
    expect(casual.openingLine(reversed: true, mode: 'plain'),
        'はじめまして！休みの日は何してる？');
    expect(casual.openingLine(reversed: false, mode: 'keigo'), casual.opener);
    expect(casual.openingLine(reversed: true, mode: 'keigo'),
        casual.alternateOpener);

    final cafe = roleplayScenarios.firstWhere((s) => s.id == 'cafe').study;
    expect(cafe.openingLine(reversed: false, mode: 'plain'), cafe.opener);
  });

  for (final size in [const Size(280, 540), const Size(1440, 900)]) {
    testWidgets('Filters and opens a scenario at ${size.width}px',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(size.width < 300 ? 1.4 : 1),
          ),
          child: child!,
        ),
        home: const ScenarioSelectionScreen(),
      ));
      await tester.pumpAndSettle();
      final serviceFilter = find.widgetWithText(FilterChip, 'Dịch vụ');
      await tester.scrollUntilVisible(serviceFilter.hitTestable(), 90);
      await tester.pumpAndSettle();
      await tester.tap(serviceFilter);
      await tester.pumpAndSettle();
      expect(find.text('Tại quán cà phê'), findsNothing);

      final parcel = find.text('Gửi bưu kiện');
      await tester.scrollUntilVisible(parcel.hitTestable(), 90);
      await tester.pumpAndSettle();
      await tester.tap(parcel);
      await tester.pumpAndSettle();

      expect(find.text('Tiếp tục chọn cách luyện'), findsOneWidget);
      final objectives = find.text('Mục tiêu luyện tập');
      await tester.scrollUntilVisible(objectives.hitTestable(), 90);
      expect(objectives, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
