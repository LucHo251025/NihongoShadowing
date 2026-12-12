import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cue labels preserve milliseconds without rounding to another second',
      () {
    const range = (start: 16.5, end: 20.0);
    expect(formatPracticeRange(range, precise: true), '00:16.500–00:20');
    expect(formatPracticeRange(range), '00:17–00:20');
  });

  test('uploaded subtitles play only within the selected range', () {
    const range = (start: 1.0, end: 3.0);
    final transcript = YoutubeDemoLesson.fromJson({
      'video_id': 'M7lc1UVf-VE',
      'range': {'start_ms': 1000, 'end_ms': 3000},
      'cues': [
        {'start_ms': 500, 'end_ms': 2000, 'text_ja': 'こんにちは'},
        {'start_ms': 2000, 'end_ms': 3500, 'text_ja': 'さようなら'},
        {'start_ms': 4000, 'end_ms': 5000, 'text_ja': 'はい'},
      ],
    }, playbackRange: range);
    expect(transcript.sentences, hasLength(2));
    expect(transcript.sentences.first.startTime, 1.0);
    expect(transcript.sentences.last.endTime, 3.0);
    expect(transcript.sentenceAt(2, range)?.kanji, 'さようなら');
    expect(transcript.assessmentReference(range), isNull);
  });

  test('loads the bundled video, dialogue and sample history', () async {
    final lesson = await YoutubeDemoLesson.load();

    expect(lesson.videoId, isNotEmpty);
    expect(lesson.sentences, hasLength(4));
    expect(lesson.transcriptVersion, (id: 'youtube_demo', revision: 2));
    expect(lesson.assessmentReference(lesson.range)?.split('\n'), hasLength(4));
    expect(lesson.history, hasLength(2));
    expect(lesson.history.every((entry) => entry.sample), isTrue);
  });

  test('can still open a cached fixture that has no sample history', () async {
    final contents = await rootBundle.loadString(YoutubeDemoLesson.assetPath);
    final data = jsonDecode(contents) as Map<String, dynamic>;
    data.remove('history');

    final lesson = YoutubeDemoLesson.fromJson(data);

    expect(lesson.videoId, isNotEmpty);
    expect(lesson.sentences, hasLength(4));
    expect(lesson.history, isEmpty);
  });
}
