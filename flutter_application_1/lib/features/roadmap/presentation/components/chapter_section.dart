import 'package:flutter/material.dart';
import '../../models/roadmap_model.dart';
import '../screens/flashcard_screen.dart';
import '../screens/vocabulary_test_screen.dart';
import '../../../shadowing/presentation/screens/shadowing_screen.dart';
import 'learning_map.dart';

class ChapterSection extends StatelessWidget {
  final ChapterModel chapter;
  final ValueChanged<String> onOpenUnit;
  final VoidCallback onReturn;

  const ChapterSection({
    super.key,
    required this.chapter,
    required this.onOpenUnit,
    required this.onReturn,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(chapter.title,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              if (chapter.statusBadge != null)
                Text(chapter.statusBadge!,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant)),
            ],
          ),
        ),
        if (chapter.lessons.isEmpty)
          const Text('Chưa có bài học trong chặng này.'),
        LearningMap(stops: [
          for (final lesson in chapter.lessons)
            MapStop(
              title: lesson.title,
              milestoneLabel: lesson.curriculumUnitId == 'intro-kana' ? 'KHỞI ĐỘNG'
                  : lesson.curriculumUnitId != null ? 'UNIT ${(int.tryParse(lesson.curriculumUnitId!.split('-u').last) ?? 1).toString().padLeft(2, '0')}' : null,
              subtitle: lesson.statusLabel,
              icon: lesson.icon,
              status: lesson.status,
              onTap: lesson.status == LessonStatus.locked
                  ? null
                  : () => _openLesson(context, lesson),
            ),
        ]),
        const SizedBox(height: 12),
        const Wrap(spacing: 18, runSpacing: 8, children: [
          _MapLegend(Icons.check_circle_outline, 'Hoàn thành'),
          _MapLegend(Icons.flag_outlined, 'Có thể học'),
          _MapLegend(Icons.lock_outline_rounded, 'Chưa mở / Đang biên soạn'),
        ]),
      ],
    );
  }

  Future<void> _openLesson(BuildContext context, LessonModel lesson) async {
    if (lesson.status == LessonStatus.locked || lesson.id == 'err_msg') return;
    if (lesson.curriculumUnitId case final unitId?) {
      onOpenUnit(unitId);
      return;
    }

    var stage = lesson.testPassed
        ? 2
        : lesson.flashcardDone
            ? 1
            : 0;
    if (lesson.status == LessonStatus.completed) {
      final selected = await showDialog<int>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text('Ôn lại · ${lesson.title}'),
          children: [
            for (final (index, label)
                in ['Thẻ từ', 'Kiểm tra từ', 'Shadowing'].indexed)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, index),
                  child: Text(label)),
          ],
        ),
      );
      if (selected == null || !context.mounted) return;
      stage = selected;
    }
    final screen = switch (stage) {
      2 => ShadowingScreen(
          topicId: lesson.topicId, lessonId: lesson.lessonId, testErrors: 0),
      1 => VocabularyTestScreen(
          topicId: lesson.topicId, lessonId: lesson.lessonId, isReview: false),
      _ => FlashcardScreen(topicId: lesson.topicId, lessonId: lesson.lessonId),
    };
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (context.mounted) onReturn();
  }
}

class _MapLegend extends StatelessWidget {
  const _MapLegend(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: colors.primary, size: 16),
      const SizedBox(width: 5),
      Text(label,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
    ]);
  }
}
