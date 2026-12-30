import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/roleplay/screens/roleplay_chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

void main() {
  testWidgets(
      'Shibuya survives permission retry, silence, cancellation and voice completion',
      (tester) async {
    final speech = _TestSpeech();
    final original = SpeechToTextPlatform.instance;
    SpeechToTextPlatform.instance = speech;
    addTearDown(() => SpeechToTextPlatform.instance = original);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final messages = <String>[];

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
          home: RoleplayChatScreen(
        title: 'Yuki',
        description: 'Cafe',
        mode: 'keigo',
        coverAsset: 'roleplay_cafe.jpg',
        roleplayService: RoleplayService(getIdToken: () async => 'test'),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Không mở được micro'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      speech.allowed = true;
      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Đang ghi âm'), findsOneWidget);
      speech.silence();
      await tester.pumpAndSettle();
      expect(find.textContaining('Không nhận diện được'), findsOneWidget);
      expect(messages, isEmpty);
      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dừng ghi'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Không nhận diện được'), findsOneWidget);

      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Không nhận diện được'), findsNothing);
      speech.result('下書き', complete: false);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(messages, isEmpty);

      // A browser lists no Japanese locale, so the chat has to name it itself.
      speech.listedLocales = [];

      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      speech.result('コーヒーを', complete: false);
      await tester.tap(find.text('Dừng ghi'));
      await tester.pump();
      expect(messages, isEmpty);
      speech.complete('コーヒーをください。');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'コーヒーをください。');
      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(messages, ['コーヒーをください。']);

      await tester.tap(find.byTooltip('Nói bằng tiếng Nhật'));
      await tester.pumpAndSettle();
      speech.complete('持ち帰りでお願いします。');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '持ち帰りでお願いします。');
      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(messages, ['コーヒーをください。', '持ち帰りでお願いします。']);
      expect(find.textContaining('Đang ghi âm'), findsNothing);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/chat')) {
                messages.add(jsonDecode(request.body)['message'] as String);
                return http.Response('{"ai_reply":"OK"}', 200);
              }
              return request.method == 'GET'
                  ? http.Response('[]', 200)
                  : http.Response('{"id":1}', 200);
            }));
  });
}

class _TestSpeech extends SpeechToTextPlatform {
  bool allowed = false;
  List<String> listedLocales = ['en_US:English', 'ja-JP:Japanese'];

  @override
  Future<bool> initialize(
          {debugLogging = false, List<SpeechConfigOption>? options}) async =>
      allowed;

  @override
  Future<List<dynamic>> locales() async => listedLocales;

  @override
  Future<bool> listen(
      {String? localeId,
      partialResults = true,
      onDevice = false,
      int listenMode = 0,
      sampleRate = 0,
      SpeechListenOptions? options}) async {
    expect(localeId, 'ja-JP');
    onStatus?.call('listening');
    return true;
  }

  @override
  Future<void> stop() async => onStatus?.call('notListening');

  @override
  Future<void> cancel() async {
    onStatus?.call('notListening');
    onStatus?.call('done');
  }

  void result(String text, {required bool complete}) =>
      onTextRecognition?.call(jsonEncode({
        'alternates': [
          {'recognizedWords': text, 'confidence': .9}
        ],
        'resultType': complete ? 2 : 1,
      }));

  void complete(String text) {
    result(text, complete: true);
    onStatus?.call('notListening');
    onStatus?.call('done');
  }

  void silence() =>
      onError?.call('{"errorMsg":"error_no_match","permanent":true}');
}
