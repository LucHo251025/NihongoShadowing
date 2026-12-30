import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/home_header.dart';
import 'package:flutter_application_1/features/home/presentation/components/mountain_scenery.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';

enum HomeStatus { loading, ready, failed, signedOut }

/// The home page: the roadmap as a trail up Mount Fuji, with the lesson to
/// continue and the other ways to practise in front of it.
class HomeDashboard extends StatelessWidget {
  final HomeStatus status;
  final String level;
  final List<LessonModel> lessons;

  /// The learner, shown with the logo on top; null when the sidebar shows them.
  final UserModel? headerUser;

  /// Width that the sidebar covers. Only the scenery runs behind it.
  final double leftInset;
  final String shadowingHint;

  /// Questions to review today; the review tile is hidden at 0.
  final int reviewCount;
  final ValueChanged<LessonModel> onOpenLesson;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenRoadmap;
  final VoidCallback onOpenShadowing;
  final VoidCallback onOpenChat;
  final VoidCallback onOpenDictionary;
  final Future<void> Function() onRefresh;

  const HomeDashboard({
    super.key,
    required this.status,
    required this.level,
    required this.lessons,
    this.headerUser,
    this.leftInset = 0,
    required this.shadowingHint,
    this.reviewCount = 0,
    required this.onOpenLesson,
    required this.onOpenReview,
    required this.onOpenRoadmap,
    required this.onOpenShadowing,
    required this.onOpenChat,
    required this.onOpenDictionary,
    required this.onRefresh,
  });

  /// The lesson to continue: one already started, else the first open one.
  LessonModel? get _next {
    final open =
        lessons.where((lesson) => lesson.status == LessonStatus.inProgress);
    return open.where((lesson) => lesson.started).firstOrNull ??
        open.firstOrNull;
  }

  int get _remaining =>
      lessons.where((lesson) => lesson.status != LessonStatus.completed).length;

  @override
  Widget build(BuildContext context) {
    final colors = SceneryColors.of(context);
    return Material(
      color: colors.skyTop,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final padding = MediaQuery.paddingOf(context);
          final free = size.width - leftInset - padding.horizontal;
          return free >= 600 && size.width > size.height
              ? _wide(context, colors, size, padding)
              : _narrow(context, colors, size, padding);
        },
      ),
    );
  }

  BoxDecoration _sky(SceneryColors colors) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.skyTop, colors.skyBottom],
        ),
      );

  /// Cards on the left, the mountain on the right.
  Widget _wide(BuildContext context, SceneryColors colors, Size size,
      EdgeInsets padding) {
    final short = size.height < 560;
    final gap = short ? 20.0 : 36.0;
    final left = padding.left + leftInset + gap;
    final right = size.width - padding.right;
    final cards = ((right - left) * 0.42).clamp(280.0, 380.0);
    final slope = left + cards + gap;
    final shape = MountainShape(
      centerX: (slope + right) / 2,
      top: math.max(padding.top + 40, size.height * 0.25),
      base: size.height * 0.9,
      maxSway: (right - slope) * 0.32,
    );
    final stops = _stops(shape);

    return DecoratedBox(
      decoration: _sky(colors),
      child: Stack(
        children: [
          Positioned.fill(child: _scenery(shape, colors, stops.length)),
          ..._stopButtons(shape, stops),
          Positioned(
            left: left - 12,
            top: 0,
            bottom: 0,
            width: cards + 24,
            child: RefreshIndicator(
              color: AppColors.learningAction,
              onRefresh: onRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(12,
                    padding.top + (short ? 16 : 40), 12, padding.bottom + 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (headerUser case final user? when !short) ...[
                      HomeHeader(user: user),
                      const SizedBox(height: 8),
                    ],
                    _title(colors, short ? 24 : 34),
                    SizedBox(height: short ? 14 : 28),
                    _LessonCard(this),
                    SizedBox(height: short ? 12 : 20),
                    if (reviewCount > 0) ...[
                      _LinkTile(link: _reviewLink, vertical: false),
                      const SizedBox(height: 12),
                    ],
                    for (final link in _links(context)) ...[
                      _LinkTile(link: link, vertical: false),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The mountain on top, the cards on the ground below it.
  Widget _narrow(BuildContext context, SceneryColors colors, Size size,
      EdgeInsets padding) {
    final width = size.width - leftInset - padding.horizontal;
    // A tablet has room to spare, so its mountain is taller.
    final height =
        (size.height * (width >= 600 ? 0.52 : 0.33)).clamp(220.0, 680.0);
    final side = math.max(20.0, (width - 620) / 2);
    final shape = MountainShape(
      centerX: padding.left + leftInset + width * 0.56,
      top: 14 + height * 0.07,
      base: height - 26,
      maxSway: width * 0.3,
    );
    final stops = _stops(shape);
    final insets = EdgeInsets.only(
      left: padding.left + leftInset + side,
      right: padding.right + side,
    );

    return RefreshIndicator(
      color: AppColors.learningAction,
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: size.height),
          child: ColoredBox(
            color: colors.ground,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: _sky(colors),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                          height: padding.top + (headerUser == null ? 28 : 0)),
                      if (headerUser case final user?)
                        Padding(
                          padding: EdgeInsets.only(left: leftInset),
                          child: HomeHeader(user: user),
                        ),
                      Padding(padding: insets, child: _title(colors, 26)),
                      SizedBox(
                        height: height,
                        child: Stack(
                          children: [
                            Positioned.fill(
                                child: _scenery(shape, colors, stops.length)),
                            ..._stopButtons(shape, stops),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: insets +
                      EdgeInsets.only(top: 4, bottom: padding.bottom + 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _LessonCard(this),
                      const SizedBox(height: 12),
                      if (reviewCount > 0) ...[
                        _LinkTile(link: _reviewLink, vertical: false),
                        const SizedBox(height: 12),
                      ],
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, link)
                                in _links(context).indexed) ...[
                              if (i > 0) const SizedBox(width: 10),
                              Expanded(
                                  child: _LinkTile(link: link, vertical: true)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _scenery(MountainShape shape, SceneryColors colors, int stops) =>
      RepaintBoundary(
        child: CustomPaint(
          painter: MountainSceneryPainter(
              shape: shape, colors: colors, stopCount: stops),
        ),
      );

  Widget _title(SceneryColors colors, double size) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Đường lên đỉnh $level',
            style: TextStyle(
              color: colors.title,
              fontSize: size,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (lessons.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _remaining == 0
                  ? 'Bạn đã lên tới đỉnh!'
                  : 'Còn $_remaining chặng nữa là tới đỉnh',
              style: TextStyle(color: colors.title, fontSize: 15),
            ),
          ],
        ],
      );

  /// The lessons around the current one, then null for the peak.
  List<int?> _stops(MountainShape shape) {
    if (lessons.isEmpty) return const [];
    final count =
        math.min(lessons.length, (shape.height / 56).floor().clamp(4, 8) - 1);
    final next = _next;
    final current = next == null ? lessons.length - 1 : lessons.indexOf(next);
    final first = (current - 1).clamp(0, lessons.length - count);
    return [for (var i = 0; i < count; i++) first + i, null];
  }

  List<Widget> _stopButtons(MountainShape shape, List<int?> stops) {
    if (stops.isEmpty) return const [];
    final next = _next;
    return [
      for (final (i, point) in shape.stops(stops.length).indexed)
        Positioned(
          left: point.dx - 24,
          top: point.dy - 24,
          child: switch (stops[i]) {
            final index? => _TrailStop(
                number: index + 1,
                label: lessons[index].title,
                status: lessons[index].status,
                current: identical(lessons[index], next),
                onTap: lessons[index].status == LessonStatus.locked
                    ? null
                    : () => onOpenLesson(lessons[index]),
              ),
            null => _TrailStop.peak(
                label: 'Đỉnh $level, xem lộ trình', onTap: onOpenRoadmap),
          },
        ),
    ];
  }

  _Link get _reviewLink => _Link(Icons.event_repeat_rounded, 'Ôn tập hôm nay',
      '$reviewCount câu đến lúc ôn lại', onOpenReview);

  List<_Link> _links(BuildContext context) => [
        _Link(Icons.record_voice_over_outlined, 'Shadowing', shadowingHint,
            onOpenShadowing),
        _Link(Icons.chat_bubble_outline_rounded, 'Chat', 'Luyện hội thoại',
            onOpenChat),
        _Link(Icons.search_rounded, 'Từ điển', 'Tra từ mới', onOpenDictionary),
      ];
}

ShapeBorder _rounded(double radius) =>
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

class _TrailStop extends StatelessWidget {
  final int? number;
  final String label;
  final LessonStatus status;
  final bool current;
  final VoidCallback? onTap;

  const _TrailStop({
    required int this.number,
    required this.label,
    required this.status,
    required this.current,
    required this.onTap,
  });

  const _TrailStop.peak({required this.label, required this.onTap})
      : number = null,
        status = LessonStatus.inProgress,
        current = false;

  @override
  Widget build(BuildContext context) {
    final done = status == LessonStatus.completed;
    final text = number == null
        ? label
        : 'Bài $number: $label'
            '${done ? ' (đã xong)' : status == LessonStatus.locked ? ' (chưa mở)' : ''}';
    const ink = AppColors.learningAction;
    return Tooltip(
      message: text,
      excludeFromSemantics: true,
      child: Semantics(
        button: onTap != null,
        label: text,
        excludeSemantics: true,
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: current ? 46 : 36,
                height: current ? 46 : 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: current ? ink : const Color(0xFFFFF4F6),
                  border: Border.all(
                    color: current ? Colors.white : const Color(0xFFF2A9B9),
                    width: current ? 4 : 2.5,
                  ),
                ),
                child: current
                    ? const Icon(Icons.play_arrow_rounded, color: Colors.white)
                    : number == null
                        ? const Icon(Icons.flag_rounded, color: ink, size: 19)
                        : done
                            ? const Icon(Icons.check_rounded,
                                color: ink, size: 19)
                            : Text(
                                '$number',
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(
                                  color: Color(0xFF8B2F4C),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LessonCard extends StatelessWidget {
  final HomeDashboard home;

  const _LessonCard(this.home);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 4,
      shadowColor: const Color(0x667A2B4A),
      surfaceTintColor: Colors.transparent,
      color: AppColors.surface(context),
      shape: _rounded(22),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _content(context),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final next = home._next;
    return switch (home.status) {
      HomeStatus.loading => [
          _note(context, 'Đang tải lộ trình của bạn…'),
          const SizedBox(height: 14),
          LinearProgressIndicator(
            color: AppColors.accent(context),
            backgroundColor:
                AppColors.softAccentSurface(context, AppColors.learningAccent),
          ),
        ],
      HomeStatus.failed => [
          _heading(context, 'Chưa tải được lộ trình'),
          const SizedBox(height: 4),
          _note(context, 'Kiểm tra kết nối mạng rồi thử lại.'),
          const SizedBox(height: 16),
          _button('Thử lại', Icons.refresh_rounded, home.onRefresh),
        ],
      HomeStatus.signedOut => [
          _heading(context, 'Đăng nhập để xem tiến độ của bạn.'),
        ],
      HomeStatus.ready when next != null => _lesson(context, next),
      HomeStatus.ready => [
          _heading(
              context,
              home.lessons.isEmpty
                  ? 'Cấp độ này chưa có bài học.'
                  : home._remaining == 0
                      ? 'Bạn đã học xong ${home.level}!'
                      : 'Xem các bài trong lộ trình.'),
          const SizedBox(height: 16),
          _button('Xem lộ trình', Icons.map_rounded, home.onOpenRoadmap),
        ],
    };
  }

  List<Widget> _lesson(BuildContext context, LessonModel lesson) {
    final total = lesson.learningStages.length;
    final done = lesson.completedStages.length;
    final stage = lesson.currentStage;
    return [
      _note(
          context,
          'Bạn đang ở chặng ${home.lessons.indexOf(lesson) + 1}'
          ' / ${home.lessons.length}'),
      const SizedBox(height: 4),
      _heading(context, lesson.title),
      if (total > 0) ...[
        const SizedBox(height: 14),
        Row(
          children: [
            for (var i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: i < done
                        ? AppColors.accent(context)
                        : i == done
                            ? AppColors.accent(context).withValues(alpha: 0.4)
                            : AppColors.border(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (stage != null) ...[
          const SizedBox(height: 8),
          _note(context,
              'Bước ${math.min(done + 1, total)}/$total: ${_stageLabel(lesson, stage)}'),
        ],
      ],
      const SizedBox(height: 16),
      _button(lesson.started ? 'Học tiếp' : 'Bắt đầu bài',
          Icons.play_arrow_rounded, () => home.onOpenLesson(lesson)),
    ];
  }

  String _stageLabel(LessonModel lesson, String stage) {
    if (lesson.learningStages.length == 2) {
      if (stage == 'flashcards') return 'Bảng chữ cái';
      if (stage == 'vocab_test') return 'Nhận diện chữ';
    }
    return studyStages[stage] ?? 'Bài học';
  }

  Widget _heading(BuildContext context, String text) => Text(
        text,
        style: TextStyle(
          color: AppColors.primaryText(context),
          fontSize: 21,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      );

  Widget _note(BuildContext context, String text) => Text(
        text,
        style: TextStyle(color: AppColors.secondaryText(context), fontSize: 14),
      );

  Widget _button(String label, IconData icon, VoidCallback onPressed) =>
      FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.learningAction,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      );
}

class _Link {
  final IconData icon;
  final String title;
  final String hint;
  final VoidCallback onTap;

  const _Link(this.icon, this.title, this.hint, this.onTap);
}

class _LinkTile extends StatelessWidget {
  final _Link link;
  final bool vertical;

  const _LinkTile({required this.link, required this.vertical});

  @override
  Widget build(BuildContext context) {
    final icon = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.softAccentSurface(context, AppColors.learningAccent),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(link.icon, color: AppColors.accent(context), size: 21),
    );
    final title = Text(
      link.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: AppColors.primaryText(context),
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      shadowColor: const Color(0x667A2B4A),
      surfaceTintColor: Colors.transparent,
      color: AppColors.surface(context),
      shape: _rounded(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: link.onTap,
        child: vertical
            ? Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [icon, const SizedBox(height: 6), title],
                ),
              )
            : Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          Text(
                            link.hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.secondaryText(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
