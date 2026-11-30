import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';
import 'package:flutter_application_1/features/roadmap/presentation/components/chapter_section.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';

void main() {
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
