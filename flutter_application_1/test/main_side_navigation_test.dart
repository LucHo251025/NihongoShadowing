import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_side_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

final _user =
    UserModel(name: 'Luc', avatarUrl: '', streakDays: 0, balanceYen: 0);

void main() {
  testWidgets('Logo sits on top and the account at the bottom', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taps = <int>[];
    for (final (expanded, height) in const [
      (true, 580.0),
      (true, 1000.0),
      (false, 580.0),
      (false, 1000.0)
    ]) {
      tester.view.physicalSize = Size(1280, height);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(children: [
            MainSideNavigation(
              key: ValueKey((expanded, height)),
              currentIndex: 0,
              expanded: expanded,
              user: _user,
              progress: 'N5 · 4%',
              onTap: taps.add,
              onToggle: () {},
            ),
          ]),
        ),
      ));
      final reason = 'expanded: $expanded, height: $height';
      expect(tester.takeException(), isNull, reason: reason);
      expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position
              .maxScrollExtent,
          0,
          reason: reason);
      final avatar = tester.getRect(find.text('L'));
      expect(tester.getRect(find.bySemanticsLabel('KageGo').first).top,
          lessThan(60),
          reason: reason);
      expect(
          avatar.top,
          greaterThan(
              tester.getRect(find.byIcon(Icons.person_outline_rounded)).bottom),
          reason: reason);
      expect(avatar.bottom, greaterThan(height - 70), reason: reason);
      expect(find.text('N5 · 4%'), expanded ? findsOneWidget : findsNothing,
          reason: reason);
      expect(find.byType(IconButton), findsOneWidget, reason: reason);
      await tester.tap(find.text('L'));
      expect(taps.last, 4, reason: reason);
    }
  });

  testWidgets('The page fills the window behind the floating sidebar',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (size, expanded, inset) in const [
      (Size(1440, 900), true, 244.0),
      (Size(820, 1180), false, 96.0),
      (Size(800, 336), false, 96.0),
    ]) {
      tester.view.physicalSize = size;
      double? given;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SidebarOverlay(
            key: ValueKey(size),
            expanded: expanded,
            verticalMargin: 4,
            pageBuilder: (leftInset) {
              given = leftInset;
              return const Placeholder();
            },
            sidebar: MainSideNavigation(
              currentIndex: 0,
              expanded: expanded,
              showBrand: size.height > 580,
              user: _user,
              onTap: (_) {},
              onToggle: () {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(tester.getRect(find.byType(Placeholder)), Offset.zero & size);
      expect(given, inset);
      expect(tester.getRect(find.byType(MainSideNavigation)).right, inset);
    }
  });

  testWidgets('Every item is in view on a phone held sideways', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final height in const [300.0, 336.0, 359.0, 900.0]) {
      tester.view.physicalSize = Size(800, height);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(children: [
            MainSideNavigation(
              currentIndex: 4,
              expanded: false,
              showBrand: false,
              user: _user,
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
