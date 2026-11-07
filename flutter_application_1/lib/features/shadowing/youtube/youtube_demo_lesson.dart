import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/shadowing_model.dart';
import 'youtube_practice_range.dart';

class YoutubeDemoLesson {
  static const assetPath = 'assets/shadowing/youtube_demo.json';

  const YoutubeDemoLesson._(
    this.videoId,
    this.range,
    this.sentences,
    this.history,
  );

  final String videoId;
  final PracticeRange range;
  final List<ShadowingSentenceModel> sentences;
  final List<YoutubePracticeHistoryEntry> history;

  static Future<YoutubeDemoLesson> load() async {
    final contents = await rootBundle.loadString(assetPath, cache: false);
    return YoutubeDemoLesson.fromJson(
      jsonDecode(contents) as Map<String, dynamic>,
    );
  }

  factory YoutubeDemoLesson.fromJson(Map<String, dynamic> data) {
    final videoId = data['video_id'] as String;
    final range = _readRange(data['range'] as Map<String, dynamic>);
    final sentences = (data['cues'] as List<dynamic>).map((item) {
      final cue = item as Map<String, dynamic>;
      final time = _readRange(cue);
      return ShadowingSentenceModel(
        title: '',
        kanji: cue['text_ja'] as String,
        furiganaHtml: '',
        romaji: '',
        hanViet: '',
        meaning: '',
        startTime: time.start,
        endTime: time.end,
      );
    });
    final historyEntries = data['history'] as List<dynamic>? ?? const [];
    final history = historyEntries.map((item) {
      final entry = item as Map<String, dynamic>;
      return YoutubePracticeHistoryEntry(
        videoId,
        entry['title'] as String,
        _readRange(entry),
        score: entry['score'] as int?,
        sample: true,
      );
    });
    return YoutubeDemoLesson._(
      videoId,
      range,
      List.unmodifiable(sentences),
      List.unmodifiable(history),
    );
  }

  static PracticeRange _readRange(Map<String, dynamic> json) => (
        start: (json['start_ms'] as int) / Duration.millisecondsPerSecond,
        end: (json['end_ms'] as int) / Duration.millisecondsPerSecond,
      );
}

class YoutubePracticeHistoryEntry {
  const YoutubePracticeHistoryEntry(
    this.videoId,
    this.title,
    this.range, {
    this.score,
    this.sample = false,
  });

  final String videoId;
  final String title;
  final PracticeRange range;
  final int? score;
  final bool sample;

  (String, PracticeRange) get clipKey => (videoId, range);
}
