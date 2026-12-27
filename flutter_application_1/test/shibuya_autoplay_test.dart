import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/utils/sample_audio_player.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/roleplay/screens/roleplay_chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/roleplay/widgets/grammar_feedback_box.dart';
import 'package:flutter_application_1/features/roleplay/widgets/suggestion_tray.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
      'Shibuya shows replies while they are spoken and recovers from audio failure',
      (tester) async {
    final audio = _TestAudio();
    const opener = 'いらっしゃいませ。';
    const reply = 'お持ち帰りですか。';
    const firstRequest = 'コーヒーをくださいでした。';
    const firstCorrection = 'コーヒーをください。';
    const secondRequest = '持ち帰りでお願いします。';
    const secondReply = 'かしこまりました。';
    final spoken = <String>[];
    var chatTurns = 0;
    var ttsFails = false;

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
          home: RoleplayChatScreen(
        title: 'Yuki',
        description: 'Cafe',
        mode: 'keigo',
        coverAsset: 'roleplay_cafe.jpg',
        openingLine: opener,
        roleplayService: RoleplayService(getIdToken: () async => 'test'),
        createVoicePlayer: () => audio,
      )));
      await tester.pumpAndSettle();
      expect(spoken, [opener]);
      expect(find.text('Yuki đang nói…'), findsOneWidget);
      expect(find.text(opener), findsOneWidget);
      expect(find.text('Chạm để nói'), findsNothing);
      audio.complete();
      await tester.pumpAndSettle();
      expect(find.text(opener), findsOneWidget);

      await tester.enterText(find.byType(TextField), firstRequest);
      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(spoken, [opener, reply]);
      expect(find.text(reply), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      expect(find.text('Yuki đang nói…'), findsOneWidget);
      audio.complete();
      await tester.pumpAndSettle();
      expect(find.text(reply), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      expect(find.text(firstRequest), findsOneWidget);
      expect(find.text(firstCorrection), findsOneWidget);
      final learnerTop = tester.getTopLeft(find.text(firstRequest)).dy;
      final feedbackTop = tester.getTopLeft(find.text(firstCorrection)).dy;
      final yukiTop = tester.getTopLeft(find.text(reply)).dy;
      expect(feedbackTop, greaterThan(learnerTop));
      expect(feedbackTop, lessThan(yukiTop));
      await tester.enterText(find.byType(TextField), secondRequest);
      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(spoken, [opener, reply, secondReply]);
      expect(find.text(reply), findsOneWidget);
      expect(find.text(secondRequest), findsOneWidget);
      expect(find.text(secondReply), findsOneWidget);
      audio.complete();
      await tester.pumpAndSettle();
      expect(find.text(secondReply), findsOneWidget);
      await tester.ensureVisible(find.text(reply));
      await tester.pumpAndSettle();
      expect(find.text(reply).hitTestable(), findsOneWidget);
      expect(find.text(firstCorrection), findsOneWidget);

      final replay = find.text('Nghe lại').last;
      await tester.ensureVisible(replay);
      await tester.pumpAndSettle();
      ttsFails = true;
      await tester.tap(replay);
      await tester.pumpAndSettle();
      expect(find.text(secondReply), findsOneWidget);
      expect(find.textContaining('Không phát được'), findsOneWidget);

      ttsFails = false;
      await tester.ensureVisible(replay);
      await tester.pumpAndSettle();
      await tester.tap(replay);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      expect(audio.stopped, isTrue);
      expect(find.text(reply), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/tts/sample')) {
                expect(request.headers['Authorization'], 'Bearer test-token');
                spoken.add(jsonDecode(request.body)['text'] as String);
                return ttsFails
                    ? http.Response('', 503)
                    : http.Response.bytes(
                        [0xff, 0xfb],
                        200,
                        headers: {'content-type': 'audio/mpeg'},
                      );
              }
              if (request.url.path.endsWith('/chat')) {
                return http.Response.bytes(
                    utf8.encode(jsonEncode(++chatTurns == 1
                        ? {
                            'ai_reply': reply,
                            'grammar_correction': {
                              'error': 'くださいでした',
                              'correction': firstCorrection,
                              'explanation': 'Use the request form.',
                            },
                          }
                        : {'ai_reply': secondReply})),
                    200,
                    headers: {
                      'content-type': 'application/json; charset=utf-8'
                    });
              }
              return request.method == 'GET'
                  ? http.Response('[]', 200)
                  : http.Response('{"id":1}', 200);
            }));
  });
  testWidgets('Interview auto-plays AI audio and aligns learner guidance right',
      (tester) async {
    final audio = _TestAudio();
    final spoken = <String>[];
    const opener = 'OPENING';
    const reply = 'INTERVIEW REPLY';
    const suggestion = 'NEXT ANSWER';
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
          home: RoleplayChatScreen(
        title: 'Yamada',
        description: 'Interview practice',
        mode: 'keigo',
        openingLine: opener,
        roleplayService: RoleplayService(getIdToken: () async => 'test'),
        createVoicePlayer: () => audio,
      )));
      await tester.pumpAndSettle();
      expect(spoken, [opener]);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      audio.complete();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'MY ANSWER');
      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(spoken, [opener, reply]);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      audio.complete();
      await tester.pumpAndSettle();
      final feedback = find.byType(GrammarFeedbackBox);
      await tester.ensureVisible(feedback);
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<Align>(find
                  .descendant(
                    of: feedback,
                    matching: find.byType(Align),
                  )
                  .first)
              .alignment,
          Alignment.centerRight);
      expect(
          tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

      // Suggestions stay hidden until asked for, then only fill the answer box.
      expect(find.text(suggestion), findsNothing);
      await tester.tap(find.text('Cần gợi ý?'));
      await tester.pumpAndSettle();
      expect(find.text('NGHĨA CỦA CÂU'), findsOneWidget);
      await tester.tap(find.text(suggestion));
      await tester.pumpAndSettle();
      expect(spoken, [opener, reply]);
      expect(find.text('Bạn có thể nói'), findsNothing);
      expect(find.text('Đổi gợi ý'), findsOneWidget);
      expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          suggestion);

      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(spoken, [opener, reply, reply]);
      expect(find.byType(SuggestionTray), findsNothing);
      audio.complete();
      await tester.pumpAndSettle();
      expect(find.text('Cần gợi ý?'), findsOneWidget);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/tts/sample')) {
                expect(request.headers['Authorization'], 'Bearer test-token');
                spoken.add(jsonDecode(request.body)['text'] as String);
                return http.Response.bytes([0xff, 0xfb], 200,
                    headers: {'content-type': 'audio/mpeg'});
              }
              if (request.url.path.endsWith('/chat')) {
                return http.Response.bytes(
                    utf8.encode(jsonEncode({
                      'ai_reply': reply,
                      'grammar_correction': {
                        'error': 'MY ANSWER',
                        'correction': 'CORRECTED',
                        'explanation': 'Explanation',
                      },
                      'suggestions': [suggestion],
                      'suggestion_translations': ['NGHĨA CỦA CÂU'],
                    })),
                    200,
                    headers: {'content-type': 'application/json'});
              }
              return request.method == 'GET'
                  ? http.Response('[]', 200)
                  : http.Response('{"id":1}', 200);
            }));
  });
}

class _TestAudio implements SampleAudioPlayer {
  VoidCallback? _onComplete;
  bool stopped = false;

  @override
  Future<void> play(List<int> mp3Bytes,
      {required VoidCallback onComplete}) async {
    stopped = false;
    _onComplete = onComplete;
  }

  void complete() => _onComplete?.call();

  @override
  Future<void> stop() async {
    stopped = true;
    _onComplete = null;
  }

  @override
  void dispose() {}

  @override
  Future<void> playUrlFromTo(String url, double startSec, double endSec,
      {required VoidCallback onComplete}) async {
    throw UnimplementedError();
  }
}
