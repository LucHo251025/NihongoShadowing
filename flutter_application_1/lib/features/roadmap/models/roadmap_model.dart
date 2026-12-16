import 'package:flutter/material.dart';

class LessonModel {
  final String id;
  final int lessonId;
  final int topicId;
  final String title;
  final String subtitle;
  final IconData icon;
  final LessonStatus status;
  final double? progress;

  final bool flashcardDone;
  final bool testPassed;
  final String? curriculumUnitId;
  final String? statusLabel;
  final Set<String> completedStages;
  final String? currentStage;
  final bool reviewDue;
  final bool started;
  final Set<String> learningStages;
  final bool isDraft;

  LessonModel({
    required this.id,
    required this.lessonId,
    required this.topicId,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.status,
    this.progress,
    this.flashcardDone = false,
    this.testPassed = false,
    this.curriculumUnitId,
    this.statusLabel,
    this.completedStages = const {},
    this.currentStage,
    this.reviewDue = false,
    this.started = false,
    this.learningStages = const {},
    this.isDraft = false,
  });
}

enum LessonStatus {
  completed,
  inProgress,
  locked,
}

class ChapterModel {
  final String id;
  final String title;
  final String? statusBadge;
  final bool isLocked;
  final List<LessonModel> lessons;
  final IconData? stampIcon;

  ChapterModel({
    required this.id,
    required this.title,
    this.statusBadge,
    required this.isLocked,
    required this.lessons,
    this.stampIcon,
  });

  int get completed =>
      lessons.where((lesson) => lesson.status == LessonStatus.completed).length;

  bool get isComplete => lessons.isNotEmpty && completed == lessons.length;
}

class RoadmapModel {
  final String title;
  final double totalProgress;
  final int completedLessons;
  final int totalLessons;
  final List<ChapterModel> chapters;

  RoadmapModel({
    required this.title,
    required this.totalProgress,
    required this.completedLessons,
    required this.totalLessons,
    required this.chapters,
  });
}
