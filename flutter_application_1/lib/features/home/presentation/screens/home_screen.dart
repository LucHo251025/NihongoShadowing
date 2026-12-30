import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/features/curriculum/presentation/open_curriculum_unit.dart';
import 'package:flutter_application_1/features/curriculum/services/daily_review_api.dart';
import 'package:flutter_application_1/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/home_dashboard.dart';
import 'package:flutter_application_1/features/home/presentation/screens/main_screen.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';
import 'package:flutter_application_1/features/roadmap/services/roadmap_catalog.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_screen.dart';
import 'package:flutter_application_1/features/shadowing/services/shadowing_progress_api.dart';

typedef _RoadmapProgress = ({String level, List<LessonModel> lessons});

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.showHeader = true,
    this.leftInset = 0,
    this.onProgress,
  });

  /// False when the sidebar already shows the logo and the learner.
  final bool showHeader;

  /// Width that the sidebar covers.
  final double leftInset;

  /// Reports the roadmap progress, such as "N5 · 4%", once it has loaded.
  final ValueChanged<String>? onProgress;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final StreamSubscription<User?> _authSubscription;
  // Shown while the page reloads, so coming back to it does not flash.
  static ({String uid, _RoadmapProgress roadmap})? _savedRoadmap;
  static ({String uid, ShadowingTopicProgress? topic})? _savedShadowing;
  static ({String uid, int count})? _savedReview;

  User? _user = FirebaseAuth.instance.currentUser;
  bool _authReady = false;
  Future<_RoadmapProgress>? _roadmap;
  ShadowingTopicProgress? _lastShadowing;
  int _reviewCount = 0;

  @override
  void initState() {
    super.initState();
    if (_savedShadowing case final saved? when saved.uid == _user?.uid) {
      _lastShadowing = saved.topic;
    }
    if (_savedReview case final saved? when saved.uid == _user?.uid) {
      _reviewCount = saved.count;
    }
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
    final lessons = await loadRoadmapLessons(level);
    if (mounted && lessons.isNotEmpty) {
      final completed = lessons
          .where((lesson) => lesson.status == LessonStatus.completed)
          .length;
      widget.onProgress
          ?.call('$level · ${(completed / lessons.length * 100).round()}%');
    }
    final roadmap = (level: level, lessons: lessons);
    _savedRoadmap = (uid: uid, roadmap: roadmap);
    return roadmap;
  }

  /// Only a hint on the Shadowing tile, so a failure leaves the tile as it is.
  Future<void> _loadShadowing(User? user) async {
    ShadowingTopicProgress? last;
    try {
      if (user != null) {
        last = (await ShadowingProgressApi(user).topics()).firstOrNull;
        _savedShadowing = (uid: user.uid, topic: last);
      }
    } catch (_) {
      return;
    }
    if (mounted && _user?.uid == user?.uid) {
      setState(() => _lastShadowing = last);
    }
  }

  /// Without a count the review tile stays as it is.
  Future<void> _loadReview(User? user) async {
    var count = 0;
    try {
      if (user != null) {
        count = await DailyReviewApi(user.uid).count();
        _savedReview = (uid: user.uid, count: count);
      }
    } catch (_) {
      return;
    }
    if (mounted && _user?.uid == user?.uid) {
      setState(() => _reviewCount = count);
    }
  }

  Future<void> _refresh() async {
    final user = _user;
    final roadmap = user == null ? null : _loadRoadmap(user.uid);
    setState(() {
      _roadmap = roadmap;
    });
    try {
      await Future.wait([
        if (roadmap != null) roadmap,
        _loadShadowing(user),
        _loadReview(user),
      ]);
    } catch (_) {
      // The lesson card shows the error and a retry button.
    }
  }

  Future<void> _openLesson(LessonModel lesson) async {
    final user = _user;
    if (user == null) return;
    await openCurriculumUnit(context, user.uid, lesson.id);
    if (mounted) await _refresh();
  }

  Future<void> _openReview() async {
    final user = _user;
    if (user == null) return;
    await openDailyReview(context, user.uid);
    if (mounted) await _refresh();
  }

  Future<void> _openShadowing() async {
    final topic = _lastShadowing;
    if (topic == null) return MainScreen.switchTab(context, 2);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShadowingScreen(segmentTopicId: topic.id),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final topic = _lastShadowing;
    final saved = _savedRoadmap;
    return FutureBuilder<_RoadmapProgress>(
      // A new learner must not see the previous one's lessons while loading.
      key: ValueKey(_user?.uid),
      initialData: saved?.uid == _user?.uid ? saved?.roadmap : null,
      future: _roadmap,
      builder: (context, snapshot) {
        final done = snapshot.connectionState == ConnectionState.done;
        return HomeDashboard(
          status: _authReady && _user == null
              ? HomeStatus.signedOut
              : done && snapshot.hasError
                  ? HomeStatus.failed
                  : snapshot.hasData
                      ? HomeStatus.ready
                      : HomeStatus.loading,
          level: snapshot.data?.level ?? 'N5',
          lessons: snapshot.data?.lessons ?? const [],
          headerUser: widget.showHeader
              ? UserModel(
                  name: _user?.displayName ?? _user?.email ?? 'Người học',
                  avatarUrl: _user?.photoURL ?? '',
                  streakDays: 0,
                  balanceYen: 0,
                )
              : null,
          leftInset: widget.leftInset,
          shadowingHint: topic == null
              ? 'Chọn bài để luyện'
              : '${topic.title} · ${topic.percent}%',
          reviewCount: _reviewCount,
          onOpenLesson: _openLesson,
          onOpenReview: _openReview,
          onOpenRoadmap: () => MainScreen.switchTab(context, 1),
          onOpenShadowing: _openShadowing,
          onOpenChat: () => MainScreen.switchTab(context, 3),
          onOpenDictionary: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const DictionaryScreen()),
          ),
          onRefresh: _refresh,
        );
      },
    );
  }
}
