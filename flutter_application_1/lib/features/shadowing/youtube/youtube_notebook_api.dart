import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';

typedef SubtitleWord = ({String text, String? lookup});
typedef NotebookPage = ({List<NotebookEntry> entries, int? nextBefore});

class NotebookEntry {
  const NotebookEntry({
    required this.id,
    required this.word,
    required this.reading,
    required this.meaning,
    required this.sentence,
    required this.translation,
    required this.videoId,
    required this.startMs,
  });

  factory NotebookEntry.fromJson(Map<String, dynamic> json) => NotebookEntry(
        id: json['id'] as int,
        word: json['word'] as String,
        reading: json['reading'] as String,
        meaning: json['meaning'] as String,
        sentence: json['sentence'] as String,
        translation: json['translation'] as String,
        videoId: json['video_id'] as String,
        startMs: json['start_ms'] as int,
      );

  final int id;
  final String word;
  final String reading;
  final String meaning;
  final String sentence;
  final String translation;
  final String videoId;
  final int startMs;
}

class YoutubeNotebookApi {
  static const _timeout = Duration(seconds: 20);
  static Uri get _url => Uri.parse('${ApiConfig.baseUrl}/youtube/notebook');

  static Future<List<SubtitleWord>> words(String sentence, {User? user}) async {
    final response = await http
        .post(
          _url.replace(path: '${_url.path}/words'),
          headers: user == null
              ? {'Content-Type': 'application/json'}
              : await _headers(user),
          body: jsonEncode({'sentence': sentence}),
        )
        .timeout(_timeout);
    _expect(response, 200);
    return [
      for (final word in _decode(response) as List)
        (text: word['text'] as String, lookup: word['lookup'] as String?),
    ];
  }

  static Future<bool> save(User user, Map<String, Object> draft) async {
    final response = await http
        .post(
          _url,
          headers: await _headers(user),
          body: jsonEncode(draft),
        )
        .timeout(_timeout);
    if (response.statusCode == 409) return false;
    _expect(response, 201);
    return true;
  }

  static Future<NotebookPage> load(User user, {int? before}) async {
    final response = await http
        .get(
          before == null
              ? _url
              : _url.replace(queryParameters: {'before': '$before'}),
          headers: await _headers(user),
        )
        .timeout(_timeout);
    _expect(response, 200);
    final data = _decode(response) as Map<String, dynamic>;
    return (
      entries: [
        for (final entry
            in (data['entries'] as List).cast<Map<String, dynamic>>())
          NotebookEntry.fromJson(entry),
      ],
      nextBefore: data['next_before'] as int?,
    );
  }

  static Future<void> remove(User user, int id) async {
    final response = await http
        .delete(
          _url.replace(path: '${_url.path}/$id'),
          headers: await _headers(user),
        )
        .timeout(_timeout);
    if (response.statusCode != 404) _expect(response, 204);
  }

  static Future<Map<String, String>> _headers(User user) async {
    final token = await user.getIdToken();
    if (token == null || FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Account changed');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
  }

  static Object? _decode(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  static void _expect(http.Response response, int status) {
    if (response.statusCode != status) {
      throw StateError('Notebook HTTP ${response.statusCode}');
    }
  }
}
