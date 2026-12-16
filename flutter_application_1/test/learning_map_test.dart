import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_chapters.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';
import 'package:flutter_application_1/features/roadmap/presentation/components/chapter_section.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';

void main() {
  LessonModel unit(int number, LessonStatus status, {bool isDraft = false}) =>
      LessonModel(
        id: 'n5-u$number',
        lessonId: number,
        topicId: 0,
        title: 'Bài học $number',
        subtitle: '',
        curriculumUnitId: 'n5-u$number',
        icon: Icons.flag_rounded,
        status: status,
        isDraft: isDraft,
      );

  testWidgets('A station offers one stamp after its last lesson',
      (tester) async {
    Future<void> render({
      required LessonStatus lastLesson,
      required bool claimed,
      required VoidCallback onClaim,
    }) async {
      final chapters = buildRoadmapChapters('N5', [
        unit(1, LessonStatus.completed),
        unit(2, LessonStatus.completed),
        unit(3, lastLesson),
        unit(4, LessonStatus.locked, isDraft: true),
      ]);
      expect(chapters.first.lessons.length, 3);
      expect(chapters.last.stampIcon, isNull);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChapterSection(
              chapter: chapters.first,
              station: 1,
              initiallyExpanded: false,
              stampClaimed: claimed,
              onClaimStamp: onClaim,
              onOpenUnit: (_) {},
              onReturn: () {},
            ),
          ),
        ),
      ));
    }

    var claims = 0;
    void claim() => claims++;
    await render(
        lastLesson: LessonStatus.inProgress, claimed: false, onClaim: claim);
    expect(find.text('2/3 bài'), findsOneWidget);
    expect(find.text('Nhận dấu'), findsNothing);

    await render(
        lastLesson: LessonStatus.completed, claimed: false, onClaim: claim);
    await tester.tap(find.text('Nhận dấu'));
    expect(claims, 1);

    await render(
        lastLesson: LessonStatus.completed, claimed: true, onClaim: claim);
    expect(find.text('Nhận dấu'), findsNothing);
    expect(find.text('Đã nhận dấu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 1100.0]) {
    testWidgets('Unit milestones and locked drafts at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? opened;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Theme(
            data: studyTheme(context),
            child: Scaffold(
                body: SingleChildScrollView(
              child: ChapterSection(
                chapter: ChapterModel(
                    id: 'N5',
                    title: 'Hành trình N5',
                    isLocked: false,
                    lessons: [
                      LessonModel(
                          id: 'n5-u001',
                          lessonId: 0,
                          topicId: 0,
                          title: 'Giới thiệu bản thân',
                          subtitle: '',
                          curriculumUnitId: 'n5-u001',
                          icon: Icons.flag,
                          status: LessonStatus.inProgress,
                          progress: 0),
                      LessonModel(
                          id: 'n5-u002',
                          lessonId: 0,
                          topicId: 0,
                          title: 'Unit dự thảo',
                          subtitle: '',
                          curriculumUnitId: 'n5-u002',
                          icon: Icons.flag,
                          status: LessonStatus.locked,
                          statusLabel: 'Đang biên soạn',
                          progress: 0),
                    ]),
                onOpenUnit: (id) => opened = id,
                onReturn: () {},
              ),
            )));
      })));
      expect(find.textContaining('UNIT 01'), findsOneWidget);
      expect(find.textContaining('UNIT 02'), findsOneWidget);
      expect(find.text('Trắc nghiệm từ'), findsNothing);
      await tester.tap(find.textContaining('UNIT 01'));
      expect(opened, 'n5-u001');
      opened = null;
      await tester.tap(find.textContaining('UNIT 02'));
      expect(opened, isNull);
      expect(tester.takeException(), isNull);
    });
  }
}
