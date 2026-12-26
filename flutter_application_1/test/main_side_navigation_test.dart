import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_side_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Every item is in view on a phone held sideways', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final height in const [336.0, 359.0, 900.0]) {
      tester.view.physicalSize = Size(800, height);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(children: [
            MainSideNavigation(
              currentIndex: 4,
              expanded: false,
              onTap: (_) {},
              onToggle: () {},
            ),
          ]),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byIcon(Icons.person_rounded)).bottom,
          lessThan(height),
          reason: '$height');
      expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position
              .maxScrollExtent,
          0,
          reason: '$height');
    }
  });
}
