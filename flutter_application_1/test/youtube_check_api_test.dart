import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_api.dart';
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
      );

  test('sends the WAV, reference, and transcript version to FastAPI', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/youtube/check/score');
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
      return http.Response.bytes(
        utf8.encode('{"status":"scored","score":0,"recognized_text":"はい"}'),
        200,
      );
    });
    addTearDown(client.close);

    final result = await submit(client);
    expect(result, (score: 0, recognized: 'はい', error: null));
  });

  test('leaves the score blank when recognition fails', () async {
    final client = MockClient((_) async => http.Response.bytes(
          utf8.encode(
              '{"status":"not_scored","score":null,"message":"Thử lại"}'),
          200,
        ));
    addTearDown(client.close);

    final result = await submit(client);
    expect(result, (score: null, recognized: null, error: 'Thử lại'));
  });
}
