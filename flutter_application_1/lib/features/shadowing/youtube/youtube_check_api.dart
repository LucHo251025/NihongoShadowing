import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../../../core/network/ai_limit_message.dart';
import 'youtube_check_marks.dart';
import 'youtube_practice_range.dart';

typedef YoutubeCheckResult = ({
  int? score,
  String? recognized,
  CheckMarks? marks,
  String? error,
});

Future<YoutubeCheckResult> scoreYoutubeCheck(
  http.Client client, {
  required Uint8List recording,
  required String videoId,
  required PracticeRange range,
  required String referenceText,
  required ({String id, int revision})? transcriptVersion,
  ({String id, String token, String title})? history,
}) async {
  int milliseconds(double time) =>
      (time * Duration.millisecondsPerSecond).round();
  final request = http.MultipartRequest(
    'POST',
    Uri.parse('${ApiConfig.baseUrl}/youtube/check/score'),
  )
    ..headers.addAll({
      if (history != null) 'Authorization': 'Bearer ${history.token}',
    })
    ..fields.addAll({
      'video_id': videoId,
      'start_ms': milliseconds(range.start).toString(),
      'end_ms': milliseconds(range.end).toString(),
      'reference_text': referenceText,
      if (history != null) ...{
        'attempt_id': history.id,
        'title': String.fromCharCodes(history.title.runes.take(200)),
      },
      if (transcriptVersion != null) ...{
        'transcript_id': transcriptVersion.id,
        'transcript_revision': transcriptVersion.revision.toString(),
      },
    })
    ..files.add(http.MultipartFile.fromBytes(
      'audio',
      recording,
      filename: 'youtube-check.wav',
    ));
  final response = await client
      .send(request)
      .then(http.Response.fromStream)
      .timeout(Duration(seconds: (range.end - range.start).ceil() + 90));
  final data = response.statusCode == 200
      ? jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>
      : const <String, dynamic>{};
  final score = data['score'];
  final recognized = data['recognized_text'];
  if (data['status'] == 'scored' &&
      score is int &&
      score >= 0 &&
      score <= 100 &&
      recognized is String &&
      recognized.trim().isNotEmpty) {
    return (
      score: score,
      recognized: recognized,
      marks: checkMarksFromJson(data),
      error: null,
    );
  }
  final message = data['message'];
  return (
    score: null,
    recognized: null,
    marks: null,
    error: response.statusCode == 401
        ? 'Hãy đăng nhập lại để chấm và lưu lịch sử.'
        : message is String
            ? message
            : aiLimitMessage(response) ?? 'Chưa chấm được. Hãy thử lại.',
  );
}
