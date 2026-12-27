import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/features/curriculum/presentation/open_curriculum_unit.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/home_header.dart';
import 'package:flutter_application_1/features/home/presentation/components/mountain_progress_widget.dart';
import 'package:flutter_application_1/features/home/presentation/components/quick_access_grid.dart';
import 'package:flutter_application_1/features/home/presentation/screens/main_screen.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';
import 'package:flutter_application_1/features/roadmap/services/roadmap_catalog.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_screen.dart';
import 'package:flutter_application_1/features/shadowing/services/shadowing_progress_api.dart';

typedef _RoadmapProgress = ({String level, List<LessonModel> lessons});

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.showHeader = true, this.onProgress});

  /// False when the sidebar already shows the logo and the learner.
  final bool showHeader;

  /// Reports the roadmap progress, such as "N5 · 4%", once it has loaded.
  final ValueChanged<String>? onProgress;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final StreamSubscription<User?> _authSubscription;
  User? _user;
  bool _authReady = false;
  Future<_RoadmapProgress>? _roadmap;
  Future<List<ShadowingTopicProgress>>? _shadowing;

  @override
  void initState() {
    super.initState();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      _user = user;
      _authReady = true;
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  Future<_RoadmapProgress> _loadRoadmap(String uid) async {
    final level = await UserPrefsService().getLevel(uid) ?? 'N5';
    final lessons = await loadRoadmapLessons(uid, level);
    if (mounted && lessons.isNotEmpty) {
      final completed = lessons
          .where((lesson) => lesson.status == LessonStatus.completed)
          .length;
      widget.onProgress
          ?.call('$level · ${(completed / lessons.length * 100).round()}%');
    }
    return (level: level, lessons: lessons);
  }

  Future<void> _refresh() async {
    final user = _user;
    final roadmap = user == null ? null : _loadRoadmap(user.uid);
    final shadowing = user == null ? null : ShadowingProgressApi(user).topics();
    setState(() {
      _roadmap = roadmap;
      _shadowing = shadowing;
    });
    try {
      await Future.wait(
          [if (roadmap != null) roadmap, if (shadowing != null) shadowing],
          eagerError: true);
    } catch (_) {
      // Each card shows its own error and retry action.
    }
  }

  Future<void> _openLesson(LessonModel lesson) async {
    final user = _user;
    if (user == null) return;
    await openCurriculumUnit(context, user.uid, lesson.id);
    if (mounted) await _refresh();
  }

  Future<void> _openShadowing(ShadowingTopicProgress topic) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShadowingScreen(segmentTopicId: topic.id),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final user = UserModel(
      name: _user?.displayName ?? _user?.email ?? 'Người học',
      avatarUrl: _user?.photoURL ?? '',
      streakDays: 0,
      balanceYen: 0,
    );

    return Scaffold(
      backgroundColor: AppColors.learningBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (widget.showHeader) HomeHeader(user: user),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.learningAccent,
                onRefresh: _refresh,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                      top: widget.showHeader ? 16 : 28, bottom: 48),
                  child: _buildDashboard(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboard() {
    if (!_authReady) return const LinearProgressIndicator();
    if (_user == null) {
      return const _ProgressCard(
        title: 'Tiến độ học tập',
        icon: Icons.menu_book_outlined,
        children: [Text('Đăng nhập để xem tiến độ của bạn.')],
      );
    }

    return FutureBuilder<_RoadmapProgress>(
      future: _roadmap,
      builder: (context, snapshot) {
        final roadmap = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        final lessons = roadmap?.lessons ?? const <LessonModel>[];
        final completed =
            lessons.where((lesson) => lesson.status == LessonStatus.completed);
        final roadmapCard = _buildRoadmapCard(
          roadmap,
          snapshot.connectionState == ConnectionState.done && snapshot.hasError,
        );
        final shadowingCard = _buildShadowingCard();
        final mountain = roadmap == null || lessons.isEmpty
            ? null
            : MountainProgressWidget(
                completedLessons: completed.length,
                totalLessons: lessons.length,
                levelLabel: roadmap.level,
                onTap: () => MainScreen.switchTab(context, 1),
              );

        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 1000) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        if (mountain != null) ...[
                          mountain,
                          const SizedBox(height: 16),
                        ],
                        const QuickAccessGrid(),
                      ],
                    ),
                  ),
                  Expanded(
                      child: Column(children: [roadmapCard, shadowingCard])),
                ],
              );
            }
            return Column(
              children: [
                if (mountain != null) ...[mountain, const SizedBox(height: 16)],
                roadmapCard,
                shadowingCard,
                const QuickAccessGrid(),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildRoadmapCard(_RoadmapProgress? roadmap, bool failed) {
    final lessons = roadmap?.lessons ?? const <LessonModel>[];
    final studied = lessons.where((lesson) => lesson.started).toList();
    final open =
        lessons.where((lesson) => lesson.status == LessonStatus.inProgress);
    final next =
        open.where((lesson) => lesson.started).firstOrNull ?? open.firstOrNull;

    return _ProgressCard(
      title: roadmap == null
          ? 'Tiến độ lộ trình'
          : 'Tiến độ lộ trình ${roadmap.level}',
      icon: Icons.menu_book_outlined,
      children: [
        if (failed)
          _retry('Chưa tải được tiến độ lộ trình.')
        else if (roadmap == null)
          const LinearProgressIndicator()
        else ...[
          if (next != null) ...[
            Text(next.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text([
              if (next.currentStage case final stage?) _stageLabel(next, stage),
              '${next.completedStages.length}/${next.learningStages.length} bước đã hoàn thành',
            ].join(' · ')),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _openLesson(next),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(next.started ? 'Học tiếp' : 'Bắt đầu bài'),
            ),
          ] else
            Text(lessons.isEmpty
                ? 'Cấp độ này chưa có bài học.'
                : 'Xem các bài trong lộ trình.'),
          if (studied.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Bài đã học (${studied.length})'),
              children: [
                for (final lesson in studied)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(lesson.title),
                    subtitle: Text(lesson.completedStages.isEmpty
                        ? 'Đang học · ${_stageLabel(lesson, lesson.currentStage ?? '')}'
                        : lesson.completedStages
                            .map((stage) => _stageLabel(lesson, stage))
                            .join(' · ')),
                    trailing: Icon(lesson.status == LessonStatus.completed
                        ? Icons.check_circle_outline
                        : Icons.chevron_right),
                    onTap: lesson.status == LessonStatus.locked
                        ? null
                        : () => _openLesson(lesson),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  String _stageLabel(LessonModel lesson, String stage) {
    if (lesson.learningStages.length == 2) {
      if (stage == 'flashcards') return 'Bảng chữ cái';
      if (stage == 'vocab_test') return 'Nhận diện chữ';
    }
    return studyStages[stage] ?? 'Bài học';
  }

  Widget _buildShadowingCard() {
    return _ProgressCard(
      title: 'Tiến độ Shadowing',
      icon: Icons.graphic_eq_rounded,
      children: [
        FutureBuilder<List<ShadowingTopicProgress>>(
          future: _shadowing,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return _retry('Chưa tải được tiến độ Shadowing.');
            }
            final topics = snapshot.data ?? const [];
            if (topics.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Chưa có bài Shadowing đã luyện.'),
                  TextButton(
                    onPressed: () => MainScreen.switchTab(context, 2),
                    child: const Text('Chọn bài Shadowing'),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _shadowingRow(topics.first),
                if (topics.length > 1)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('Các bài đã luyện khác (${topics.length - 1})'),
                    children: [
                      for (final topic in topics.skip(1)) _shadowingRow(topic)
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _shadowingRow(ShadowingTopicProgress topic) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(topic.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${topic.practiced}/${topic.total} câu đã luyện · ${topic.percent}%'),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: topic.total == 0 ? 0 : topic.practiced / topic.total,
            color: AppColors.learningAccent,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openShadowing(topic),
    );
  }

  Widget _retry(String message) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          TextButton(onPressed: _refresh, child: const Text('Thử lại')),
        ],
      );
}

class _ProgressCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _ProgressCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      color: AppColors.surface(context),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.learningAccent),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(title,
                        style: Theme.of(context).textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}
