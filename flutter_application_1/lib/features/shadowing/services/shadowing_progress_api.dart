import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;

class ShadowingTopicProgress {
  final int id;
  final String title;
  final int practiced;
  final int total;

  const ShadowingTopicProgress({
    required this.id,
    required this.title,
    required this.practiced,
    required this.total,
  });

  int get percent => total == 0 ? 0 : (practiced * 100 / total).floor();
}

class ShadowingProgressApi {
  final User user;
  const ShadowingProgressApi(this.user);

  Future<List<ShadowingTopicProgress>> topics() async {
    final rows = await _get('/progress');
    return [
      for (final row in rows)
        ShadowingTopicProgress(
          id: row['id'],
          title: row['title'],
          practiced: row['practiced'],
          total: row['total'],
        ),
    ];
  }

  Future<Map<int, Map<String, dynamic>>> segments(int topicId) async {
    final rows = await _get('/$topicId/progress');
    return {for (final row in rows) row['segment_id'] as int: row};
  }

  Future<void> save(
    int topicId,
    int segmentId, {
    required int accuracy,
    required int fluency,
    required int prosody,
    required bool passed,
  }) async {
    final response = await http.put(
      _uri('/$topicId/progress/$segmentId'),
      headers: await _headers(),
      body: jsonEncode({
        'accuracy': accuracy,
        'fluency': fluency,
        'prosody': prosody,
        'passed': passed,
      }),
    );
    if (response.statusCode != 204) {
      throw StateError('Không lưu được tiến độ Shadowing.');
    }
  }

  Uri _uri(String path) =>
      Uri.parse('${ApiConfig.baseUrl}/segment-topics$path');

  Future<Map<String, String>> _headers() async {
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Vui lòng đăng nhập lại.');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
  }

  Future<List<Map<String, dynamic>>> _get(String path) async {
    final response = await http.get(_uri(path), headers: await _headers());
    if (response.statusCode != 200) {
      throw StateError('Không tải được tiến độ Shadowing.');
    }
    return (jsonDecode(utf8.decode(response.bodyBytes)) as List)
        .cast<Map<String, dynamic>>();
  }
}
