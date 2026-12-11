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

  Future<RoadmapModel> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final level =
        uid == null ? 'N5' : await UserPrefsService().getLevel(uid) ?? 'N5';
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/curriculum/units?level=$level'),
      headers: {'X-Firebase-UID': uid ?? 'mock_user_id'},
    );
    if (response.statusCode != 200) throw StateError('Không tải được bản đồ.');
    final catalog = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    final lessons = catalog.map((raw) {
      final completed =
          (raw['completed_stages'] as List).cast<String>().toSet();
      final required = (raw['learning_stages'] as List?)?.cast<String>() ?? studyStages.keys.toList();
      final done = required.every(completed.contains);
      return LessonModel(
        id: raw['unit_id'],
        lessonId: 0,
        topicId: 0,
        curriculumUnitId: raw['unit_id'],
        title: raw['title_vi'],
        subtitle: raw['unit_id'].toString().toUpperCase(),
        icon: raw['lesson_kind'] == 'kana_foundation' ? Icons.translate_rounded : Icons.flag_rounded,
        status: done
            ? LessonStatus.completed
            : raw['unlocked'] == true
                ? LessonStatus.inProgress
                : LessonStatus.locked,
        statusLabel: raw['status_label'],
        progress: required.where(completed.contains).length / required.length,
        completedStages: completed,
        currentStage: raw['current_stage'],
        reviewDue: raw['review_due'] == true,
      );
    }).toList();
    if (mounted) _level = level;
    final completed =
        lessons.where((l) => l.status == LessonStatus.completed).length;
    if (lessons.isNotEmpty && completed == lessons.length) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _offerNextLevel(level, uid));
    }
    return RoadmapModel(
      title: 'Bản đồ học tập',
      totalProgress: lessons.isEmpty ? 0 : completed / lessons.length,
      completedLessons: completed,
      totalLessons: lessons.length,
      chapters: [
        ChapterModel(
            id: level,
            title: 'Hành trình $level',
            statusBadge: '${lessons.length} cột mốc',
            isLocked: false,
            lessons: lessons)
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
              if (roadmap.totalLessons == 0) {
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
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  children: [
                    Center(
                        child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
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
