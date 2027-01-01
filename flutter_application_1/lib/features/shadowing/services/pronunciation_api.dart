import 'dart:convert';

import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';

class PronunciationWeek {
  /// The Monday the week starts on.
  final DateTime start;

  /// Average accuracy, or null in a week without practice.
  final int? accuracy;
  final int attempts;

  const PronunciationWeek({
    required this.start,
    required this.accuracy,
    required this.attempts,
  });
}

class HardWord {
  final String word;
  final String reading;
  final int times;
  final String sentence;
  final String translation;

  /// The sentence to practise again; null when it no longer exists.
  final int? segmentId;

  /// The part of the video the sentence comes from; null for Shadowing.
  final YoutubePracticeHistoryEntry? video;

  const HardWord({
    required this.word,
    required this.reading,
    required this.times,
    required this.sentence,
    this.translation = '',
    this.segmentId,
    this.video,
  });
}

/// One kind of practice. Each is scored in its own way, so they are not mixed.
class PracticeScores {
  final int attempts;
  final List<PronunciationWeek> weeks;

  const PracticeScores({this.attempts = 0, this.weeks = const []});

  factory PracticeScores.fromJson(Map<String, dynamic> json) => PracticeScores(
        attempts: json['attempts'],
        weeks: [
          for (final week in json['weeks'])
            PronunciationWeek(
              start: DateTime.parse(week['start']),
              accuracy: week['accuracy'],
              attempts: week['attempts'],
            ),
        ],
      );
}

class PronunciationProfile {
  final PracticeScores shadowing;
  final PracticeScores youtube;
  final List<HardWord> words;

  const PronunciationProfile({
    required this.shadowing,
    this.youtube = const PracticeScores(),
    required this.words,
  });

  factory PronunciationProfile.fromJson(Map<String, dynamic> json) =>
      PronunciationProfile(
        shadowing: PracticeScores.fromJson(json),
        youtube: json['youtube'] == null
            ? const PracticeScores()
            : PracticeScores.fromJson(json['youtube']),
        words: [
          for (final word in json['words'])
            HardWord(
              word: word['word'],
              reading: word['reading'],
              times: word['times'],
              sentence: word['sentence'],
              translation: word['translation'] ?? '',
              segmentId: word['segment_id'],
              video: word['video'] == null
                  ? null
                  : YoutubePracticeHistoryEntry.fromAssessment(word['video']),
            ),
        ],
      );
}

Future<PronunciationProfile> loadPronunciationProfile() async {
  final response = await http.get(
    Uri.parse('${ApiConfig.baseUrl}/pronunciation/profile'),
    headers: await learnerHeaders(),
  );
  if (response.statusCode != 200) {
    throw StateError('Chưa tải được hồ sơ phát âm.');
  }
  return PronunciationProfile.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)));
}
