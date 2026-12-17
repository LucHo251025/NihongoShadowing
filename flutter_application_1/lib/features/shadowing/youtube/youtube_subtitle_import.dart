import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_range.dart';

typedef YoutubeSubtitleImport = ({
  YoutubeDemoLesson transcript,
  bool hasOverlaps,
  bool hasTimingAdjustments,
});

const _maxSubtitleBytes = 512 * 1024;

class YoutubeSubtitleException implements Exception {
  const YoutubeSubtitleException(this.message);

  final String message;
}

Future<YoutubeSubtitleImport?> importYoutubeSubtitles(
  String videoId,
  PracticeRange range, {
  String? token,
  bool edited = false,
}) async {
  final selection = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: edited ? ['json'] : ['srt', 'vtt'],
    withData: false,
    withReadStream: true,
  );
  if (selection == null) return null;
  final file = selection.files.single;
  if (file.size > _maxSubtitleBytes) {
    throw const YoutubeSubtitleException('File phụ đề vượt quá 512 KiB.');
  }
  if (file.size == 0 || (file.readStream == null && file.path == null)) {
    throw const YoutubeSubtitleException('Không đọc được file phụ đề.');
  }
  final stream = file.readStream ?? file.xFile.openRead();
  final rangeMs = _subtitleRange(range);
  final http.MultipartFile upload;
  if (edited) {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > _maxSubtitleBytes) {
        throw const YoutubeSubtitleException('File phụ đề vượt quá 512 KiB.');
      }
      bytes.add(chunk);
    }
    final content = bytes.takeBytes();
    _validateRevisionClip(content, videoId, rangeMs);
    upload = http.MultipartFile.fromBytes('file', content, filename: file.name);
  } else {
    upload = http.MultipartFile('file', stream, file.size, filename: file.name);
  }

  final request = http.MultipartRequest(
    'POST',
    _subtitleUri(edited ? '/revisions' : ''),
  )
    ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
    ..fields.addAll({
      'video_id': videoId,
      ...rangeMs.map((key, value) => MapEntry(key, '$value')),
    })
    ..files.add(upload);
  final client = http.Client();
  try {
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 30));
    return _readSubtitles(response, videoId, range);
  } finally {
    client.close();
  }
}

void _validateRevisionClip(
  Uint8List bytes,
  String videoId,
  Map<String, int> rangeMs,
) {
  final Object? data;
  try {
    data = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const YoutubeSubtitleException(
        'File JSON không hợp lệ. Hãy giữ cấu trúc của file đã tải xuống.');
  }
  if (data
      case {
        'video_id': String fileVideoId,
        'range': {'start_ms': int start, 'end_ms': int end},
      }) {
    if (fileVideoId != videoId) {
      throw const YoutubeSubtitleException('File JSON thuộc video khác.');
    }
    if (start != rangeMs['start_ms'] || end != rangeMs['end_ms']) {
      final fileRange = formatPracticeRange(
          (start: start / 1000, end: end / 1000),
          precise: true);
      final selectedRange = formatPracticeRange(
        (start: rangeMs['start_ms']! / 1000, end: rangeMs['end_ms']! / 1000),
        precise: true,
      );
      throw YoutubeSubtitleException(
          'File JSON thuộc đoạn $fileRange. Đoạn đang mở là $selectedRange.');
    }
    return;
  }
  throw const YoutubeSubtitleException(
      'File JSON thiếu mã video hoặc mốc đoạn. Hãy dùng file đã tải từ app.');
}

Future<YoutubeSubtitleImport?> fetchCurrentYoutubeSubtitles(
  String videoId,
  PracticeRange range, {
  required String token,
}) async {
  final response = await http.get(
    _subtitleUri('/current').replace(queryParameters: {
      'video_id': videoId,
      ..._subtitleRange(range).map((key, value) => MapEntry(key, '$value')),
    }),
    headers: {'Authorization': 'Bearer $token'},
  ).timeout(const Duration(seconds: 20));
  if (response.statusCode == 204) return null;
  return _readSubtitles(response, videoId, range);
}

Future<YoutubeSubtitleImport> generateYoutubeSubtitles(
  String videoId,
  PracticeRange range, {
  required String token,
}) async {
  final response = await http
      .post(
        _subtitleUri('/generate'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'video_id': videoId, ..._subtitleRange(range)}),
      )
      .timeout(const Duration(seconds: 120));
  return _readSubtitles(response, videoId, range);
}

Future<void> exportYoutubeSubtitles(YoutubeDemoLesson lesson) async {
  final version = lesson.transcriptVersion!;
  final rangeMs = _subtitleRange(lesson.range);
  final file = const JsonEncoder.withIndent('  ').convert({
    'video_id': lesson.videoId,
    'range': rangeMs,
    'transcript': {'id': version.id, 'revision': version.revision},
    'cues': [
      for (final cue in lesson.sentences)
        {
          ..._subtitleRange(cue.sourceRange),
          'text_ja': cue.kanji,
          'translation_vi': cue.meaning,
        },
    ],
  });
  await FilePicker.saveFile(
    fileName: 'youtube-${lesson.videoId}-${rangeMs['start_ms']}-'
        '${rangeMs['end_ms']}-v${version.revision}.json',
    bytes: Uint8List.fromList(utf8.encode(file)),
  );
}

Uri _subtitleUri(String suffix) =>
    Uri.parse('${ApiConfig.baseUrl}/youtube/transcript$suffix');

Map<String, int> _subtitleRange(PracticeRange range) => {
      'start_ms': (range.start * Duration.millisecondsPerSecond).round(),
      'end_ms': (range.end * Duration.millisecondsPerSecond).round(),
    };

YoutubeSubtitleImport _readSubtitles(
    http.Response response, String videoId, PracticeRange range) {
  final body = jsonDecode(utf8.decode(response.bodyBytes));
  if (response.statusCode != 200) {
    final detail = body is Map<String, dynamic> ? body['detail'] : null;
    throw YoutubeSubtitleException(
      detail is String ? detail : 'Máy chủ không trả được phụ đề.',
    );
  }
  final data = body as Map<String, dynamic>;
  final transcript = YoutubeDemoLesson.fromJson(data, playbackRange: range);
  final expected = _subtitleRange(range);
  final received = _subtitleRange(transcript.range);
  if (transcript.videoId != videoId ||
      transcript.sentences.isEmpty ||
      received['start_ms'] != expected['start_ms'] ||
      received['end_ms'] != expected['end_ms']) {
    throw const YoutubeSubtitleException('Phản hồi phụ đề không hợp lệ.');
  }
  return (
    transcript: transcript,
    hasOverlaps: data['has_overlaps'] == true,
    hasTimingAdjustments: data['timing_adjustments'] is Map,
  );
}
