import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/home_dashboard.dart';
import 'package:flutter_application_1/features/home/presentation/components/mountain_scenery.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';
import 'package:flutter_test/flutter_test.dart';

LessonModel _lesson(int i, LessonStatus status) => LessonModel(
      id: 'u$i',
      lessonId: i,
      topicId: 1,
      title: 'Bài học $i',
      subtitle: '',
      icon: Icons.book,
      status: status,
      started: status != LessonStatus.locked,
      learningStages: const {'flashcards', 'vocab_test', 'grammar_lesson'},
      completedStages: const {'flashcards'},
      currentStage: 'vocab_test',
    );

/// [done] lessons finished, then one open, then locked ones.
List<LessonModel> _lessons(int done, [int total = 26]) => [
      for (var i = 1; i <= total; i++)
        _lesson(
            i,
            i <= done
                ? LessonStatus.completed
                : i == done + 1
                    ? LessonStatus.inProgress
                    : LessonStatus.locked),
    ];

const _sizes = [
  (Size(320, 568), 0.0),
  (Size(412, 915), 0.0),
  (Size(800, 360), 96.0),
  (Size(914, 411), 96.0),
  (Size(820, 1180), 96.0),
  (Size(1440, 900), 244.0),
  (Size(2560, 1300), 244.0),
];

void main() {
  Future<List<String>> pump(
    WidgetTester tester,
    Size size, {
    double leftInset = 0,
    HomeStatus status = HomeStatus.ready,
    List<LessonModel> lessons = const [],
    Brightness brightness = Brightness.light,
    double textScale = 1,
    int reviewCount = 0,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final events = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: HomeDashboard(
          key: UniqueKey(),
          status: status,
          level: 'N5',
          lessons: lessons,
          headerUser: leftInset > 200
              ? null
              : UserModel(
                  name: 'Luc', avatarUrl: '', streakDays: 0, balanceYen: 0),
          leftInset: leftInset,
          shadowingHint: 'Chọn bài để luyện',
          onOpenLesson: (lesson) => events.add(lesson.id),
          reviewCount: reviewCount,
          onOpenReview: () => events.add('review'),
          onOpenRoadmap: () => events.add('roadmap'),
          onOpenShadowing: () => events.add('shadowing'),
          onOpenChat: () => events.add('chat'),
          onOpenDictionary: () => events.add('dictionary'),
          onRefresh: () async => events.add('refresh'),
        ),
      ),
    ));
    return events;
  }

  testWidgets('Everything fits and stays clear of the sidebar at every size',
      (tester) async {
    for (final (size, inset) in _sizes) {
      for (final done in const [0, 1, 13, 25, 26]) {
        for (final scale in const [1.0, 1.5]) {
          await pump(tester, size,
              leftInset: inset,
              lessons: _lessons(done),
              textScale: scale,
              reviewCount: done);
          final reason = '$size, $done done, text x$scale';
          expect(tester.takeException(), isNull, reason: reason);
          for (final finder in [
            find.byType(Tooltip),
            find.byType(FilledButton),
          ]) {
            for (final element in finder.evaluate()) {
              final rect = tester.getRect(find.byWidget(element.widget));
              expect(rect.left, greaterThanOrEqualTo(inset), reason: reason);
              expect(rect.right, lessThanOrEqualTo(size.width), reason: reason);
            }
          }
        }
      }
    }
  });

  testWidgets('Stops on the trail do not cover each other', (tester) async {
    for (final (size, inset) in _sizes) {
      await pump(tester, size, leftInset: inset, lessons: _lessons(3));
      final centers = [
        for (final element in find.byType(Tooltip).evaluate())
          tester.getCenter(find.byWidget(element.widget)),
      ];
      expect(centers.length, greaterThanOrEqualTo(4));
      for (var i = 1; i < centers.length; i++) {
        expect((centers[i] - centers[i - 1]).distance, greaterThan(40),
            reason: '$size');
        expect(centers[i].dy, lessThan(centers[i - 1].dy), reason: '$size');
      }
    }
  });

  testWidgets('The trail opens done and current lessons, not locked ones',
      (tester) async {
    final events = await pump(tester, const Size(1440, 900),
        leftInset: 244, lessons: _lessons(3));
    expect(find.text('Bạn đang ở chặng 4 / 26'), findsOneWidget);
    expect(find.text('Còn 23 chặng nữa là tới đỉnh'), findsOneWidget);
    expect(find.text('Bước 2/3: Trắc nghiệm từ'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.tap(find.text('5'), warnIfMissed: false);
    await tester.tap(find.byIcon(Icons.flag_rounded));
    await tester.tap(find.text('Học tiếp'));
    await tester.tap(find.text('Chat'));
    await tester.tap(find.text('Từ điển'));
    await tester.tap(find.text('Shadowing'));
    expect(events, ['u3', 'roadmap', 'u4', 'chat', 'dictionary', 'shadowing']);
  });

  testWidgets('The review tile shows only when something is due',
      (tester) async {
    for (final (size, inset) in _sizes) {
      await pump(tester, size, leftInset: inset, lessons: _lessons(3));
      expect(find.text('Ôn tập hôm nay'), findsNothing);
      final events = await pump(tester, size,
          leftInset: inset, lessons: _lessons(3), reviewCount: 12);
      expect(find.text('12 câu đến lúc ôn lại'), findsOneWidget);
      await tester.ensureVisible(find.text('Ôn tập hôm nay'));
      await tester.tap(find.text('Ôn tập hôm nay'));
      expect(events, ['review'], reason: '$size');
    }
  });

  testWidgets('Loading, failed, empty, and finished pages say so',
      (tester) async {
    for (final brightness in Brightness.values) {
      for (final (size, inset) in _sizes) {
        await pump(tester, size,
            leftInset: inset,
            status: HomeStatus.loading,
            brightness: brightness);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        await pump(tester, size,
            leftInset: inset, status: HomeStatus.signedOut);
        expect(find.textContaining('Đăng nhập'), findsOneWidget);
        await pump(tester, size, leftInset: inset);
        expect(find.text('Cấp độ này chưa có bài học.'), findsOneWidget);
        await pump(tester, size, leftInset: inset, lessons: _lessons(26));
        expect(find.text('Bạn đã học xong N5!'), findsOneWidget);
        await pump(tester, size, leftInset: inset, lessons: _lessons(0, 1));
        expect(find.text('Bạn đang ở chặng 1 / 1'), findsOneWidget);
        final events = await pump(tester, size,
            leftInset: inset, status: HomeStatus.failed);
        await tester.ensureVisible(find.text('Thử lại'));
        await tester.tap(find.text('Thử lại'));
        expect(events, ['refresh']);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    }
  });

  test('The trail climbs inside the mountain', () {
    const shape =
        MountainShape(centerX: 500, top: 100, base: 700, maxSway: 300);
    for (final count in const [2, 4, 8]) {
      final stops = shape.stops(count);
      expect(stops, hasLength(count));
      for (final stop in stops) {
        final t = (stop.dy - shape.top) / shape.height;
        expect((stop.dx - shape.centerX).abs(), lessThan(shape.halfWidth(t)));
      }
    }
  });
}
