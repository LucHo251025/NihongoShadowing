import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_application_1/features/curriculum/presentation/achievement_collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/features/curriculum/presentation/open_curriculum_unit.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/roadmap/services/roadmap_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/roadmap_chapters.dart';
import '../../models/roadmap_model.dart';
import '../components/chapter_section.dart';
import '../components/roadmap_header.dart';

class RoadmapScreen extends StatefulWidget {
  const RoadmapScreen({super.key});

  @override
  State<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends State<RoadmapScreen> {
  static const _levels = ['N5', 'N4', 'N3', 'N2', 'N1'];
  late Future<RoadmapModel> _roadmap;
  String _level = 'N5';
  final _stamps = SharedPreferencesAsync();
  final _claimed = <String>{};
  bool _claiming = false;

  @override
  void initState() {
    super.initState();
    _roadmap = _load();
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() {
      _roadmap = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder presents the connection error and retry action.
    }
  }

  Future<RoadmapModel> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final level =
        uid == null ? 'N5' : await UserPrefsService().getLevel(uid) ?? 'N5';
    final lessons = await loadRoadmapLessons(uid, level);
    final chapters = buildRoadmapChapters(level, lessons);
    if (uid != null) {
      try {
        final claimed = await Future.wait([
          for (final chapter
              in chapters.where((chapter) => chapter.stampIcon != null))
            _stamps
                .getBool(_stampKey(uid, chapter))
                .then((claimed) => claimed == true ? chapter.id : null),
        ]);
        _claimed.addAll(claimed.whereType<String>());
      } catch (error) {
        debugPrint('Could not load roadmap stamps: $error');
      }
    }
    if (mounted) _level = level;
    final available = lessons.where((lesson) => !lesson.isDraft).toList();
    final completed =
        available.where((l) => l.status == LessonStatus.completed).length;
    return RoadmapModel(
      title: 'Bản đồ học tập',
      totalProgress: available.isEmpty ? 0 : completed / available.length,
      completedLessons: completed,
      totalLessons: available.length,
      chapters: chapters,
    );
  }

  Future<void> _offerNextLevel(String next) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final advance = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hoàn thành chặng $_level'),
        content: Text(
            'Bạn có thể tiếp tục với chặng $next hoặc ôn lại các bài đã học.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Ôn lại')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Sang $next')),
        ],
      ),
    );
    if (advance != true || !mounted) return;
    await UserPrefsService().saveLevel(uid, next);
    if (mounted) await _refresh();
  }

  Future<void> _openUnit(String unitId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await openCurriculumUnit(context, uid, unitId);
    if (mounted) await _refresh();
  }

  String _stampKey(String uid, ChapterModel chapter) =>
      'roadmap-stamp:$uid:${chapter.id}';

  Future<void> _claimStamp(ChapterModel chapter) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null ||
        !chapter.isComplete ||
        _claiming ||
        _claimed.contains(chapter.id)) {
      return;
    }
    setState(() => _claiming = true);
    try {
      await _stamps.setBool(_stampKey(uid, chapter), true);
      if (!mounted) return;
      setState(() => _claimed.add(chapter.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Đã thêm dấu ${chapter.title} vào sổ dấu.'),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Chưa lưu được dấu trạm. Hãy thử nhận lại.'),
      ));
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  void _showStampBook(List<ChapterModel> stations) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .75,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text('Sổ dấu $_level',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              for (final (index, station) in stations.indexed)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _claimed.contains(station.id)
                        ? const Color(0xFFFFE8B5)
                        : Theme.of(context).colorScheme.primaryContainer,
                    foregroundColor: _claimed.contains(station.id)
                        ? const Color(0xFF795014)
                        : Theme.of(context).colorScheme.onPrimaryContainer,
                    child: Icon(station.stampIcon),
                  ),
                  title: Text('Trạm ${index + 1} · ${station.title}'),
                  subtitle: Text(_claimed.contains(station.id)
                      ? 'Đã nhận dấu'
                      : station.isComplete
                          ? 'Có thể nhận dấu trên bản đồ'
                          : '${station.completed}/${station.lessons.length} bài hoàn thành'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: studyTheme(context),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: FutureBuilder<RoadmapModel>(
            future: _roadmap,
            builder: (context, snapshot) {
              final roadmap = snapshot.data;
              if (snapshot.hasError) {
                return Center(
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Không tải được lộ trình.'),
                    TextButton(
                        onPressed: _refresh, child: const Text('Thử lại')),
                  ],
                ));
              }
              if (roadmap == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (roadmap.chapters.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.map_outlined, size: 48),
                        const SizedBox(height: 12),
                        Text('Chưa tải được bài học $_level.'),
                        const SizedBox(height: 8),
                        const Text('Vui lòng tải lại lộ trình.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Tải lại'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final stations = roadmap.chapters
                  .where((chapter) => chapter.stampIcon != null)
                  .toList();
              final visible = stations
                  .where((chapter) => !chapter.isLocked && !chapter.isComplete);
              final current = visible.firstOrNull;
              final next = current?.lessons
                  .where((lesson) => lesson.status == LessonStatus.inProgress)
                  .firstOrNull;
              final stampCount = stations
                  .where((chapter) => _claimed.contains(chapter.id))
                  .length;
              final levelIndex = _levels.indexOf(_level);
              final nextLevel = levelIndex >= 0 &&
                      levelIndex + 1 < _levels.length &&
                      roadmap.chapters.every((chapter) => chapter.isComplete)
                  ? _levels[levelIndex + 1]
                  : null;
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                      16, 20, 16, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    Center(
                        child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RoadmapHeader(
                            title: roadmap.title,
                            progress: roadmap.totalProgress,
                            completed: roadmap.completedLessons,
                            total: roadmap.totalLessons,
                            levelBadge: _level,
                            nextLesson: next?.title,
                            onContinue:
                                next == null ? null : () => _openUnit(next.id),
                          ),
                          AchievementCollection(
                            uid: FirebaseAuth.instance.currentUser?.uid,
                            learnerName: FirebaseAuth.instance.currentUser?.displayName,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 20, bottom: 12),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Text('Các chặng học',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        )),
                                if (stations.isNotEmpty)
                                  OutlinedButton.icon(
                                    onPressed: () => _showStampBook(stations),
                                    icon: const Icon(
                                        Icons.workspace_premium_outlined),
                                    label: Text(
                                        'Sổ dấu · $stampCount/${stations.length}'),
                                  ),
                                if (nextLevel != null)
                                  FilledButton(
                                    onPressed: () => _offerNextLevel(nextLevel),
                                    child: Text('Sang $nextLevel'),
                                  ),
                              ],
                            ),
                          ),
                          for (final (index, chapter)
                              in roadmap.chapters.indexed)
                            ChapterSection(
                                key: ValueKey(chapter.id),
                                chapter: chapter,
                                station: chapter.stampIcon == null
                                    ? null
                                    : index + 1,
                                initiallyExpanded: chapter == current,
                                stampClaimed: _claimed.contains(chapter.id),
                                onClaimStamp: _claiming ||
                                        FirebaseAuth.instance.currentUser ==
                                            null
                                    ? null
                                    : () => _claimStamp(chapter),
                                onOpenUnit: _openUnit,
                                onReturn: _refresh),
                        ],
                      ),
                    )),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
