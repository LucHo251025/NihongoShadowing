import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/features/curriculum/presentation/curriculum_screen.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';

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
  String? _levelPrompted;

  @override
  void initState() {
    super.initState();
    _roadmap = _load();
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _roadmap = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder presents the connection error and retry action.
    }
  }

  Future<LessonModel?> _unitOne(String uid) async {
    try {
      final api = HttpCurriculumApi(uid: uid);
      final progress = await api.progress();
      final state = progress['state'] as Map;
      final action = progress['next_action'] as Map;
      final completed = studyStages.keys
          .where((stage) => (state[stage] as Map?)?['completed'] == true)
          .toSet();
      final done = completed.length == studyStages.length;
      final label = switch (action['action']) {
        'review_due' => 'Có bài ôn đến hạn',
        'session_complete' => 'Hoàn thành',
        'complete_prerequisites' => 'Bắt đầu · Thẻ từ',
        _ => 'Học tiếp · ${studyStages[action['stage']] ?? 'Bài học'}',
      };
      return LessonModel(
        id: api.unitId,
        lessonId: 0,
        topicId: 0,
        curriculumUnitId: api.unitId,
        title: 'Giới thiệu bản thân',
        subtitle: 'UNIT 01  ·  N5',
        icon: Icons.style_outlined,
        status: done ? LessonStatus.completed : LessonStatus.inProgress,
        statusLabel: label,
        progress: completed.length / studyStages.length,
        completedStages: completed,
        currentStage: action['action'] == 'complete_prerequisites'
            ? 'flashcards'
            : action['stage'] as String?,
        reviewDue: action['action'] == 'review_due',
      );
    } catch (error) {
      debugPrint('[Roadmap] Unit 1: $error');
      return null;
    }
  }

  Future<RoadmapModel> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final level =
        uid == null ? 'N5' : await UserPrefsService().getLevel(uid) ?? 'N5';
    final pilot = uid != null && level == 'N5'
        ? _unitOne(uid)
        : Future<LessonModel?>.value();
    final headers = {'X-Firebase-UID': uid ?? 'mock_user_id'};
    var lessons = <LessonModel>[];
    var catalogLoaded = false;
    try {
      final responses = await Future.wait([
        http.get(Uri.parse('${ApiConfig.baseUrl}/lessons/?limit=200'),
            headers: headers),
        http.get(Uri.parse('${ApiConfig.baseUrl}/progress/'), headers: headers),
      ]);
      if (responses.first.statusCode != 200) {
        throw StateError('Không tải được danh sách bài học.');
      }
      final catalog = (jsonDecode(utf8.decode(responses.first.bodyBytes))
              as List)
          .cast<Map<String, dynamic>>()
          .where((lesson) => lesson['level'] == level)
          .toList()
        ..sort((a, b) => ((a['order_index'] as int?) ?? 0)
            .compareTo((b['order_index'] as int?) ?? 0));
      final records = responses.last.statusCode == 200
          ? jsonDecode(utf8.decode(responses.last.bodyBytes)) as List
          : const [];
      final progress = {
        for (final record in records) record['lesson_id']: record
      };
      for (final raw in catalog) {
        final id = raw['id'] as int;
        final record = progress[id];
        final topics = raw['shadowing_topics'] as List? ?? [];
        final flashcardDone = record?['flashcard_done'] == true;
        final testPassed = record?['test_passed'] == true;
        final done = record?['lesson_completed'] == true;
        final open = record != null ||
            lessons.isEmpty ||
            lessons.last.status == LessonStatus.completed;
        final status = done
            ? LessonStatus.completed
            : open
                ? LessonStatus.inProgress
                : LessonStatus.locked;
        final step = testPassed
            ? 'Shadowing'
            : flashcardDone
                ? 'Kiểm tra từ'
                : 'Thẻ từ';
        final order = raw['order_index'] ?? lessons.length + 1;
        lessons.add(LessonModel(
          id: '$id',
          lessonId: id,
          topicId: topics.isEmpty ? 0 : (topics.first['id'] as int?) ?? 0,
          title: raw['chapter_name']?.toString() ?? 'Bài $order',
          subtitle: 'CHỦ ĐỀ  ·  BÀI $order',
          icon: Icons.menu_book_outlined,
          status: status,
          statusLabel: status == LessonStatus.inProgress
              ? '${flashcardDone || testPassed ? 'Học tiếp' : 'Bắt đầu'} · $step'
              : null,
          progress: done
              ? 1
              : ([
                    flashcardDone,
                    testPassed,
                    record?['shadowing_passed'] == true
                  ].where((value) => value).length /
                  3),
          flashcardDone: flashcardDone || done,
          testPassed: testPassed || done,
        ));
      }
      catalogLoaded = true;
    } catch (error) {
      debugPrint('[Roadmap] Danh sách bài: $error');
      lessons = [];
    }
    final legacyChapterComplete = catalogLoaded &&
        lessons.isNotEmpty &&
        lessons.every((lesson) => lesson.status == LessonStatus.completed);
    final unit = await pilot;
    if (unit != null) lessons.insert(0, unit);
    if (!catalogLoaded && unit == null) {
      throw StateError('Không tải được lộ trình.');
    }
    if (mounted) _level = level;
    final completed = lessons
        .where((lesson) => lesson.status == LessonStatus.completed)
        .length;
    final total = lessons.length;
    if (legacyChapterComplete) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _offerNextLevel(level, uid));
    }
    return RoadmapModel(
      title: 'Bản đồ học tập',
      totalProgress: total == 0 ? 0 : completed / total,
      completedLessons: completed,
      totalLessons: total,
      chapters: [
        ChapterModel(
          id: level,
          title: 'Chặng $level',
          statusBadge: '$total bài học',
          isLocked: false,
          lessons: lessons,
        ),
      ],
    );
  }

  Future<void> _offerNextLevel(String level, String? uid) async {
    final index = _levels.indexOf(level);
    if (!mounted ||
        uid == null ||
        _level != level ||
        _levelPrompted == level ||
        index < 0 ||
        index == _levels.length - 1) {
      return;
    }
    _levelPrompted = level;
    final next = _levels[index + 1];
    final advance = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hoàn thành chặng $level'),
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
    await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CurriculumScreen(
              api: HttpCurriculumApi(uid: uid, unitId: unitId)),
        ));
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: studyTheme(context),
      child: Scaffold(
        body: SafeArea(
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
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  children: [
                    Center(
                        child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RoadmapHeader(
                            title: roadmap.title,
                            progress: roadmap.totalProgress,
                            completed: roadmap.completedLessons,
                            total: roadmap.totalLessons,
                            levelBadge: _level,
                          ),
                          for (final chapter in roadmap.chapters)
                            ChapterSection(
                                chapter: chapter,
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
