import 'dart:convert';
import 'dart:math' as math;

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
    this.transcriptVersion,
  );

  final String videoId;
  final PracticeRange range;
  final List<YoutubePracticeSentence> sentences;
  final List<YoutubePracticeHistoryEntry> history;
  final ({String id, int revision})? transcriptVersion;
  bool get canEdit => transcriptVersion?.id.startsWith('ai_') ?? false;

  static Future<YoutubeDemoLesson> load() async {
    final contents = await rootBundle.loadString(assetPath, cache: false);
    return YoutubeDemoLesson.fromJson(
      jsonDecode(contents) as Map<String, dynamic>,
    );
  }

  factory YoutubeDemoLesson.fromJson(
    Map<String, dynamic> data, {
    PracticeRange? playbackRange,
  }) {
    final videoId = data['video_id'] as String;
    final range = _readRange(data['range'] as Map<String, dynamic>);
    final sentences = (data['cues'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((cue) => YoutubePracticeSentence.fromJson(
              cue,
              playbackRange: playbackRange,
            ))
        .where((sentence) => sentence.startTime < sentence.endTime);
    final historyEntries = data['history'] as List<dynamic>? ?? const [];
    final metadata = data['transcript'] as Map<String, dynamic>?;
    final transcriptVersion =
        switch ((metadata?['id'], metadata?['revision'])) {
      (String id, int revision) => (id: id, revision: revision),
      _ => null,
    };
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
      transcriptVersion,
    );
  }

  String? assessmentReference(PracticeRange range) {
    int milliseconds(double time) =>
        (time * Duration.millisecondsPerSecond).round();
    final start = milliseconds(range.start);
    final end = milliseconds(range.end);
    final text = <String>[];
    for (final sentence in sentences) {
      final source = sentence.sourceRange;
      final cueStart = milliseconds(source.start);
      final cueEnd = milliseconds(source.end);
      if (cueEnd <= start || cueStart >= end) continue;
      if (cueStart < start || cueEnd > end) return null;
      text.add(sentence.kanji.trim());
    }
    final reference = text.join('\n').trim();
    return reference.isEmpty ? null : reference;
  }

  YoutubePracticeSentence? sentenceAt(double position, PracticeRange range) {
    for (final sentence in sentences) {
      if (position >= sentence.startTime &&
          position < sentence.endTime &&
          sentence.isWithin(range)) {
        return sentence;
      }
    }
    return null;
  }
}

class YoutubePracticeSentence extends ShadowingSentenceModel {
  YoutubePracticeSentence._({
    required super.kanji,
    required super.furiganaHtml,
    required super.meaning,
    required super.startTime,
    required super.endTime,
    required this.kana,
    required this.sourceRange,
  }) : super(romaji: '', hanViet: '');

  final String? kana;
  final PracticeRange sourceRange;

  factory YoutubePracticeSentence.fromJson(
    Map<String, dynamic> cue, {
    PracticeRange? playbackRange,
  }) {
    final time = _readRange(cue);
    final tokens = (cue['tokens'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final kana = StringBuffer();
    final furigana = StringBuffer();
    var hasFurigana = false;
    for (final token in tokens) {
      final text = token['text'] as String;
      final reading = token['reading'] as String?;
      if (reading == null || reading.isEmpty) {
        kana.write(text);
        furigana.write(text);
      } else {
        kana.write(reading);
        furigana.write('<ruby>$text<rt>$reading</rt></ruby>');
        hasFurigana = true;
      }
    }
    return YoutubePracticeSentence._(
      kanji: cue['text_ja'] as String,
      furiganaHtml: hasFurigana ? furigana.toString() : '',
      kana: tokens.isEmpty ? null : kana.toString(),
      sourceRange: time,
      meaning: cue['translation_vi'] as String? ?? '',
      startTime: math.max(time.start, playbackRange?.start ?? time.start),
      endTime: math.min(time.end, playbackRange?.end ?? time.end),
    );
  }

  bool isWithin(PracticeRange range) =>
      startTime >= range.start && endTime <= range.end;
}

PracticeRange _readRange(Map<String, dynamic> json) => (
      start: (json['start_ms'] as int) / Duration.millisecondsPerSecond,
      end: (json['end_ms'] as int) / Duration.millisecondsPerSecond,
    );

class YoutubePracticeHistoryEntry {
  const YoutubePracticeHistoryEntry(
    this.videoId,
    this.title,
    this.range, {
    this.score,
    this.sample = false,
    this.assessment = false,
    this.attemptId,
    this.transcriptVersion,
  });

  final String videoId;
  final String title;
  final PracticeRange range;
  final int? score;
  final bool sample;
  final bool assessment;
  final String? attemptId;
  final ({String id, int revision})? transcriptVersion;

  (String, int, int) get clipKey => (
        videoId,
        (range.start * Duration.millisecondsPerSecond).round(),
        (range.end * Duration.millisecondsPerSecond).round(),
      );

  factory YoutubePracticeHistoryEntry.fromAssessment(
          Map<String, dynamic> json) =>
      YoutubePracticeHistoryEntry(
        json['video_id'] as String,
        json['title'] as String,
        _readRange(json),
        score: json['score'] as int?,
        assessment: true,
        attemptId: json['attempt_id'] as String?,
        transcriptVersion: switch ((
          json['transcript_id'],
          json['transcript_revision']
        )) {
          (String id, int revision) => (id: id, revision: revision),
          _ => null,
        },
      );
}
