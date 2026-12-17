import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/achievement_collection.dart';

const award = <String, dynamic>{
  'id': 'test-certificate-id',
  'code': 'n5-course-completed-v1',
  'earned_at': '2026-12-16T10:00:00Z',
};

void main() {
  testWidgets('Earned medal opens the account certificate at phone width',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: AchievementCollection(
        uid: 'alice',
        learnerName: 'Minh Huyền',
        loader: (uid) async {
          expect(uid, 'alice');
          return [award];
        },
      )),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Huy chương hoàn thành N5'), findsOneWidget);
    await tester.tap(find.text('Xem chứng nhận'));
    await tester.pumpAndSettle();
    expect(find.text('CHỨNG NHẬN HOÀN THÀNH'), findsOneWidget);
    expect(find.text('Minh Huyền'), findsOneWidget);
    expect(find.text('25/25 bài học hoàn tất'), findsOneWidget);
    expect(find.text('Mã thành tích test-certificate-id'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('CHỨNG NHẬN HOÀN THÀNH'), findsNothing);
  });

  testWidgets('No medal for incomplete account and account changes reload',
      (tester) async {
    final requests = <String>[];
    Future<List<Map<String, dynamic>>> loader(String uid) async {
      requests.add(uid);
      return uid == 'alice' ? [award] : [];
    }

    Widget app(String uid) => MaterialApp(
        home: Scaffold(body: AchievementCollection(uid: uid, loader: loader)));
    await tester.pumpWidget(app('bob'));
    await tester.pumpAndSettle();
    expect(find.byType(N5Medal), findsNothing);
    await tester.pumpWidget(app('alice'));
    await tester.pumpAndSettle();
    expect(find.byType(N5Medal), findsOneWidget);
    await tester.pumpWidget(app('bob'));
    await tester.pumpAndSettle();
    expect(find.byType(N5Medal), findsNothing);
    expect(requests, ['bob', 'alice', 'bob']);
  });

  testWidgets('Award load failure offers retry without inventing an award',
      (tester) async {
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AchievementCollection(
      uid: 'alice',
      loader: (uid) async {
        attempts++;
        if (attempts == 1) throw Exception('offline');
        return [award];
      },
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(N5Medal), findsNothing);
    await tester.tap(find.text('Tải lại huy chương'));
    await tester.pumpAndSettle();
    expect(find.byType(N5Medal), findsOneWidget);
  });
}
