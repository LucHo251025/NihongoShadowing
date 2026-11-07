import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads the bundled video, dialogue and sample history', () async {
    final lesson = await YoutubeDemoLesson.load();

    expect(lesson.videoId, isNotEmpty);
    expect(lesson.sentences, hasLength(4));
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
