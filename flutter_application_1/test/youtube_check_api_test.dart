import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_api.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_demo_lesson.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_history_api.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_subtitle_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<YoutubeCheckResult> submit(http.Client client) => scoreYoutubeCheck(
        client,
        recording: Uint8List.fromList(ascii.encode('RIFF test audio')),
        videoId: 'M7lc1UVf-VE',
        range: (start: 1.5, end: 3),
        referenceText: 'こんにちは。',
        transcriptVersion: (id: 'demo', revision: 2),
        history: (
          id: 'b58132e7-2919-406f-bfb5-01b94f70e450',
          token: 'test-id-token',
          title: 'Demo',
        ),
      );

  test('sends the WAV, reference, and transcript version to FastAPI', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/youtube/check/score');
      expect(request.headers['authorization'], 'Bearer test-id-token');
      expect(
          request.headers['content-type'], startsWith('multipart/form-data'));
      final body = utf8.decode(request.bodyBytes);
      expect(body, contains('filename="youtube-check.wav"'));
      expect(body, contains('RIFF test audio'));
      expect(
        body,
        matches(
            RegExp(r'name="reference_text"\r\n(?:[^\r\n]+\r\n)*\r\nこんにちは。')),
      );
      expect(body, contains('name="start_ms"\r\n\r\n1500'));
      expect(body, contains('name="end_ms"\r\n\r\n3000'));
      expect(body, contains('name="transcript_id"\r\n\r\ndemo'));
      expect(body, contains('name="transcript_revision"\r\n\r\n2'));
      expect(
          body,
          contains(
              'name="attempt_id"\r\n\r\nb58132e7-2919-406f-bfb5-01b94f70e450'));
      expect(body, contains('name="title"\r\n\r\nDemo'));
      return http.Response.bytes(
        utf8.encode('{"status":"scored","score":0,"recognized_text":"はい"}'),
        200,
      );
    });
    addTearDown(client.close);

    final result = await submit(client);
    expect(result, (score: 0, recognized: 'はい', marks: null, error: null));
  });

  test('reads where the recording differs from the subtitle', () async {
    final client = MockClient((_) async => http.Response.bytes(
          utf8.encode(jsonEncode({
            'status': 'scored',
            'score': 80,
            'recognized_text': 'こんばんは。',
            'reference_marks': [
              {'text': 'こん', 'correct': true},
              {'text': 'にち', 'correct': false},
              {'text': 'は。', 'correct': true},
            ],
            'recognized_marks': [
              {'text': 'こん', 'correct': true},
              {'text': 'ばん', 'correct': false},
              {'text': 'は。', 'correct': true},
            ],
          })),
          200,
        ));
    addTearDown(client.close);

    final marks = (await submit(client)).marks!;
    expect(marks.reference[1], (text: 'にち', correct: false));
    expect(marks.recognized[1], (text: 'ばん', correct: false));
  });

  test("shows the server's message when today's turns are used up", () async {
    const message = 'Bạn đã dùng hết 60 lượt chấm điểm YouTube hôm nay.';
    http.Response refused = http.Response.bytes(
        utf8.encode(jsonEncode({'detail': message})), 429);
    final client = MockClient((_) async => refused);
    addTearDown(client.close);

    expect((await submit(client)).error, message);
    expect(RoleplayRequestException.fromResponse(refused).limitMessage, message);
    refused = http.Response('Too many requests', 429);
    expect((await submit(client)).error, contains('hết lượt AI hôm nay'));
  });

  test('leaves the score blank when recognition fails', () async {
    final client = MockClient((_) async => http.Response.bytes(
          utf8.encode(
              '{"status":"not_scored","score":null,"message":"Thử lại"}'),
          200,
        ));
    addTearDown(client.close);

    final result = await submit(client);
    expect(result, (score: null, recognized: null, marks: null, error: 'Thử lại'));
  });

  test('saved history restores the exact clip and a blank score', () {
    final entry = YoutubePracticeHistoryEntry.fromAssessment({
      'video_id': 'M7lc1UVf-VE',
      'title': 'Demo',
      'start_ms': 24011,
      'end_ms': 36789,
      'score': null,
      'attempt_id': 'attempt-id',
      'transcript_id': 'original-subtitle',
      'transcript_revision': 1,
    });
    expect(entry.videoId, 'M7lc1UVf-VE');
    expect(entry.range, (start: 24.011, end: 36.789));
    expect(entry.assessment, isTrue);
    expect(entry.score, isNull);
    expect(entry.transcriptVersion, (id: 'original-subtitle', revision: 1));
  });

  test('generates a bilingual transcript for the selected video clip',
      () async {
    const range = (start: 24.011, end: 36.789);
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/youtube/transcript/generate');
      expect(request.headers['authorization'], 'Bearer test-id-token');
      expect(jsonDecode(request.body), {
        'video_id': 'M7lc1UVf-VE',
        'start_ms': 24011,
        'end_ms': 36789,
      });
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'video_id': 'M7lc1UVf-VE',
            'range': {'start_ms': 24011, 'end_ms': 36789},
            'transcript': {'id': 'ai_example', 'revision': 1},
            'cues': [
              {
                'start_ms': 25001,
                'end_ms': 30012,
                'text_ja': 'こんにちは。',
                'translation_vi': 'Xin chào.',
              },
            ],
          })),
          200);
    });
    addTearDown(client.close);
    final result = await http.runWithClient(
      () => generateYoutubeSubtitles('M7lc1UVf-VE', range,
          token: 'test-id-token'),
      () => client,
    );
    expect(result.transcript.canEdit, isTrue);
    expect(result.transcript.sentences.single.meaning, 'Xin chào.');
    expect(result.transcript.assessmentReference(range), 'こんにちは。');
  });

  test('uses the account token and the saved version to reopen subtitles',
      () async {
    const entry = YoutubePracticeHistoryEntry(
      'M7lc1UVf-VE',
      'Demo',
      (start: 24.011, end: 36.789),
      attemptId: 'attempt-id',
      transcriptVersion: (id: 'original-subtitle', revision: 1),
    );
    final client = MockClient((request) async {
      expect(request.url.path, '/youtube/check/history/attempt-id/transcript');
      expect(request.headers['authorization'], 'Bearer test-id-token');
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'video_id': entry.videoId,
            'range': {'start_ms': 24011, 'end_ms': 36789},
            'transcript': {'id': 'original-subtitle', 'revision': 1},
            'cues': [
              {'start_ms': 25001, 'end_ms': 30012, 'text_ja': 'こんにちは。'}
            ],
          })),
          200);
    });
    addTearDown(client.close);
    final transcript = await http.runWithClient(
      () => loadHistoryTranscript(
        token: 'test-id-token',
        attemptId: 'attempt-id',
        entry: entry,
      ),
      () => client,
    );
    expect(transcript?.sentences.single.startTime, 25.001);
    expect(transcript?.assessmentReference(entry.range), 'こんにちは。');
  });
}
