import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import 'youtube_demo_lesson.dart';

typedef YoutubeHistoryPage = ({
  List<YoutubePracticeHistoryEntry> entries,
  int? nextOffset,
});

Future<YoutubeHistoryPage> loadYoutubeHistory({
  required String token,
  required int offset,
}) async {
  final uri = Uri.parse('${ApiConfig.baseUrl}/youtube/check/history')
      .replace(queryParameters: {'offset': offset.toString()});
  final response = await http.get(uri, headers: {
    'Authorization': 'Bearer $token'
  }).timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    throw StateError('YouTube history HTTP ${response.statusCode}');
  }
  final data =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  final entries = (data['entries'] as List).cast<Map<String, dynamic>>();
  return (
    entries: entries.map(YoutubePracticeHistoryEntry.fromAssessment).toList(),
    nextOffset: data['next_offset'] as int?,
  );
}
