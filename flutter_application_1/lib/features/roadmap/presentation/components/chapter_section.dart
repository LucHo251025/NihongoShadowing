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
  final int? station;
  final bool initiallyExpanded;
  final bool stampClaimed;
  final VoidCallback? onClaimStamp;

  const ChapterSection({
    super.key,
    required this.chapter,
    required this.onOpenUnit,
    required this.onReturn,
    this.station,
    this.initiallyExpanded = true,
    this.stampClaimed = false,
    this.onClaimStamp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stamp = chapter.stampIcon;
    final canClaim = stamp != null && chapter.isComplete && !stampClaimed;
    final count = chapter.lessons.length;
    final stationTitle =
        station == null ? chapter.title : 'Trạm $station · ${chapter.title}';
    final status = stampClaimed
        ? 'Đã nhận dấu'
        : chapter.isLocked
            ? 'Chưa mở'
            : stamp == null
                ? chapter.statusBadge
                : '${chapter.completed}/$count bài';
    final stops = [
      for (final lesson in chapter.lessons)
        MapStop(
          title: lesson.title,
          milestoneLabel: _unitLabel(lesson.curriculumUnitId),
          subtitle: lesson.statusLabel,
          icon: lesson.icon,
          status: lesson.status,
          progress: lesson.progress,
          onTap: lesson.status == LessonStatus.locked
              ? null
              : () => _openLesson(context, lesson),
        ),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: canClaim
              ? const Color(0xFFD9AD56)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExpansionTile(
            key: PageStorageKey('${chapter.id}:$initiallyExpanded'),
            initiallyExpanded: initiallyExpanded,
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            leading: CircleAvatar(
              backgroundColor: canClaim
                  ? const Color(0xFFFFE8B5)
                  : theme.colorScheme.primaryContainer,
              foregroundColor: canClaim
                  ? const Color(0xFF795014)
                  : theme.colorScheme.onPrimaryContainer,
              child: Icon(stampClaimed
                  ? Icons.verified_rounded
                  : stamp ?? Icons.menu_book_outlined),
            ),
            title: Text(stationTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                )),
            subtitle: status == null ? null : Text(status),
            children: [
              if (stops.isEmpty)
                const Text('Chưa có bài học trong chặng này.')
              else
                LearningMap(stops: stops),
              if (stamp != null && !chapter.isComplete)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    const Icon(Icons.workspace_premium_outlined,
                        size: 18, color: Color(0xFF896016)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            'Hoàn thành $count bài để nhận dấu ${chapter.title}.')),
                  ]),
                ),
            ],
          ),
          if (canClaim)
            ColoredBox(
              color: const Color(0xFFFFF1D2),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    const Text('Dấu trạm đã mở',
                        style: TextStyle(
                          color: Color(0xFF60420E),
                          fontWeight: FontWeight.w700,
                        )),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF795014),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: onClaimStamp,
                      icon: const Icon(Icons.redeem_rounded, size: 18),
                      label: const Text('Nhận dấu'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String? _unitLabel(String? id) {
    if (id == 'intro-kana') return 'KHỞI ĐỘNG';
    if (id == null) return null;
    final unit = int.tryParse(id.split('-u').last);
    return unit == null ? null : 'UNIT ${unit.toString().padLeft(2, '0')}';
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
