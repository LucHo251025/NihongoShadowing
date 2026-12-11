import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_range.dart';

typedef YoutubeSubtitleImport = ({
  YoutubeDemoLesson transcript,
  bool hasOverlaps,
});

class YoutubeSubtitleException implements Exception {
  const YoutubeSubtitleException(this.message);

  final String message;
}

Future<YoutubeSubtitleImport?> importYoutubeSubtitles(
  String videoId,
  PracticeRange range, {
  String? token,
}) async {
  final selection = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['srt', 'vtt'],
    withData: false,
    withReadStream: true,
  );
  if (selection == null) return null;
  final file = selection.files.single;
  if (file.size > 512 * 1024) {
    throw const YoutubeSubtitleException('File phụ đề vượt quá 512 KiB.');
  }
  if (file.size == 0 || (file.readStream == null && file.path == null)) {
    throw const YoutubeSubtitleException('Không đọc được file phụ đề.');
  }
  final stream = file.readStream ?? file.xFile.openRead();

  int milliseconds(double seconds) =>
      (seconds * Duration.millisecondsPerSecond).round();
  final request = http.MultipartRequest(
    'POST',
    Uri.parse('${ApiConfig.baseUrl}/youtube/transcript'),
  )
    ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
    ..fields.addAll({
      'video_id': videoId,
      'start_ms': milliseconds(range.start).toString(),
      'end_ms': milliseconds(range.end).toString(),
    })
    ..files.add(
        http.MultipartFile('file', stream, file.size, filename: file.name));
  final client = http.Client();
  try {
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 30));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200) {
      final detail = body is Map<String, dynamic> ? body['detail'] : null;
      throw YoutubeSubtitleException(
        detail is String ? detail : 'Máy chủ từ chối file phụ đề.',
      );
    }
    final data = body as Map<String, dynamic>;
    final transcript = YoutubeDemoLesson.fromJson(data, playbackRange: range);
    if (transcript.videoId != videoId || transcript.sentences.isEmpty) {
      throw const YoutubeSubtitleException('Phản hồi phụ đề không hợp lệ.');
    }
    return (transcript: transcript, hasOverlaps: data['has_overlaps'] == true);
  } finally {
    client.close();
  }
}
