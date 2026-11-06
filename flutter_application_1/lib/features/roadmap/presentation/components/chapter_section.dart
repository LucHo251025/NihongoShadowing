import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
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
    final topics = chapter.lessons
        .where((lesson) => lesson.curriculumUnitId == null)
        .toList();
    final units =
        chapter.lessons.where((lesson) => lesson.curriculumUnitId != null);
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
        for (final unit in units) _unitMap(context, unit),
        if (topics.isNotEmpty) ...[
          if (units.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 26, bottom: 12),
              child:
                  Text('Bài theo chủ đề', style: theme.textTheme.titleMedium),
            ),
          LearningMap(stops: [
            for (final lesson in topics)
              MapStop(
                title: lesson.title,
                icon: lesson.icon,
                status: lesson.status,
                onTap: lesson.status == LessonStatus.locked
                    ? null
                    : () => _openLesson(context, lesson),
              ),
          ]),
        ],
      ],
    );
  }

  Widget _unitMap(BuildContext context, LessonModel unit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const icons = {
      'flashcards': Icons.style_outlined,
      'vocab_test': Icons.spellcheck_rounded,
      'grammar_lesson': Icons.menu_book_outlined,
      'grammar_test': Icons.rule_rounded,
      'integration': Icons.edit_note_rounded,
      'shadowing_handoff': Icons.headphones_rounded,
    };
    void open() => onOpenUnit(unit.curriculumUnitId!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Wrap(
            spacing: 20,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.subtitle,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      )),
                  const SizedBox(height: 4),
                  Text(unit.title,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                      '${unit.completedStages.length}/${studyStages.length} điểm đã qua',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant)),
                ],
              ),
              FilledButton.icon(
                onPressed: open,
                icon: Icon(unit.reviewDue
                    ? Icons.event_repeat_outlined
                    : Icons.arrow_forward_rounded),
                label: Text(unit.reviewDue
                    ? 'Ôn tập đến hạn'
                    : unit.status == LessonStatus.completed
                        ? 'Xem kết quả'
                        : 'Vào bài'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LearningMap(stops: [
          for (final stage in studyStages.entries)
            MapStop(
              title: stage.value,
              icon: icons[stage.key]!,
              status: unit.completedStages.contains(stage.key)
                  ? LessonStatus.completed
                  : unit.currentStage == stage.key
                      ? LessonStatus.inProgress
                      : LessonStatus.locked,
              onTap: unit.currentStage == stage.key ? open : null,
            ),
        ]),
        const SizedBox(height: 12),
        const Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _MapLegend(Icons.check_circle_outline, 'Đã qua'),
            _MapLegend(Icons.adjust_rounded, 'Đang học'),
            _MapLegend(Icons.lock_outline_rounded, 'Chưa mở'),
          ],
        ),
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
