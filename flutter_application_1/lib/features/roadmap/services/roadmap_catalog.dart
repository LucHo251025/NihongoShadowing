import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/roadmap/models/roadmap_model.dart';

Future<List<LessonModel>> loadRoadmapLessons(String level) async {
  final uri = Uri.parse('${ApiConfig.baseUrl}/curriculum/units')
      .replace(queryParameters: {'level': level});
  final response = await http.get(
    uri,
    headers: await learnerHeaders(),
  );
  if (response.statusCode != 200) {
    throw StateError('Không tải được lộ trình.');
  }

  final catalog = (jsonDecode(utf8.decode(response.bodyBytes)) as List)
      .cast<Map<String, dynamic>>();
  return catalog.map((unit) {
    final id = unit['unit_id'] as String;
    final isKana = unit['lesson_kind'] == 'kana_foundation';
    final required =
        (unit['learning_stages'] as List?)?.cast<String>().toSet() ??
            (isKana ? {'flashcards', 'vocab_test'} : studyStages.keys.toSet());
    final completed = (unit['completed_stages'] as List)
        .cast<String>()
        .where(required.contains)
        .toSet();
    final unlocked = unit['unlocked'] == true;
    final done = required.isNotEmpty && completed.length == required.length;
    return LessonModel(
      id: id,
      lessonId: 0,
      topicId: 0,
      curriculumUnitId: id,
      title: unit['title_vi'],
      subtitle: id.toUpperCase(),
      icon: isKana ? Icons.translate_rounded : Icons.flag_rounded,
      status: done
          ? LessonStatus.completed
          : unlocked
              ? LessonStatus.inProgress
              : LessonStatus.locked,
      statusLabel: unit['status_label'],
      isDraft: unit['status'] == 'draft_auto_partition_not_publishable',
      progress: required.isEmpty ? 0 : completed.length / required.length,
      learningStages: required,
      completedStages: completed,
      currentStage: unit['current_stage'],
      reviewDue: unit['review_due'] == true,
      started: completed.isNotEmpty ||
          unit['started'] == true ||
          unit['status_label'] == 'Học tiếp',
    );
  }).toList();
}
