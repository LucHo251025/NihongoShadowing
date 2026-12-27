import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_side_navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';

void main() {
  testWidgets('MyApp can be constructed', (WidgetTester tester) async {
    expect(const MyApp(), isA<MyApp>());
  });

  testWidgets('Compact sidebar reveals aligned labels on hover',
      (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            MainSideNavigation(
              currentIndex: 0,
              expanded: false,
              user: UserModel(
                name: 'Luc',
                avatarUrl: '',
                streakDays: 0,
                balanceYen: 0,
              ),
              onTap: (index) => selected = index,
              onToggle: () {},
            ),
            const Expanded(child: SizedBox()),
          ],
        ),
      ),
    ));

    final icon = find.byIcon(Icons.home_rounded);
    final originalCenter = tester.getCenter(icon);
    expect(find.text('Trang chủ'), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(400, 120));
    await mouse.moveTo(originalCenter);
    await tester.pumpAndSettle();

    final label = find.text('Trang chủ');
    expect(label, findsOneWidget);
    expect(tester.getCenter(icon), originalCenter);
    expect(tester.getCenter(label).dy, originalCenter.dy);
    await tester.tap(find.text('Shadowing'));
    expect(selected, 2);

    await mouse.moveTo(const Offset(400, 120));
    await tester.pumpAndSettle();
    expect(label, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
