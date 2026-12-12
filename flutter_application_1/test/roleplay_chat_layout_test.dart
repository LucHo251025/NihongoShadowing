import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/roleplay/screens/roleplay_chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final size in [const Size(1280, 720), const Size(390, 740)]) {
    testWidgets('Roleplay keeps the chat visible at ${size.width}px',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: RoleplayChatScreen(
            title: 'Restaurant',
            description: 'Order a meal.',
            mode: 'plain',
            roleplayService:
                RoleplayService(getIdToken: () async => 'test-token'),
          ),
        ));
        await tester.pumpAndSettle();
      },
          () => MockClient((request) async {
                if (request.method == 'GET') {
                  return http.Response(
                    '[{"id":1,"title":"Restaurant","description":"Order a meal."}]',
                    200,
                  );
                }
                return http.Response('{"id":1}', 200);
              }));

      final input = find.byType(TextField);
      expect(find.text('TÌNH HUỐNG LUYỆN TẬP').hitTestable(), findsOneWidget);
      expect(find.textContaining('Bối cảnh đã sẵn sàng').hitTestable(),
          findsOneWidget);
      expect(tester.getRect(input).bottom, greaterThan(size.height - 30));
      expect(tester.widget<TextField>(input).readOnly, isFalse);
    });
  }

  testWidgets('Roleplay recovers from session and chat failures',
      (tester) async {
    var createAttempts = 0;
    var chatAttempts = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        home: RoleplayChatScreen(
          title: 'Restaurant',
          description: 'Order a meal.',
          mode: 'plain',
          roleplayService:
              RoleplayService(getIdToken: () async => 'test-token'),
        ),
      ));
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      expect(tester.widget<TextField>(input).readOnly, isTrue);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).readOnly, isFalse);

      await tester.enterText(input, '水をください。');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller?.text, '水をください。');
      expect(find.textContaining('AI tạm thời không khả dụng'), findsOneWidget);

      await tester.tap(find.byTooltip('Gửi câu trả lời'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller?.text, isEmpty);
      expect(find.text('水をください。'), findsOneWidget);
      expect(find.text('はい、どうぞ。'), findsOneWidget);
    },
        () => MockClient((request) async {
              if (request.method == 'GET') {
                return http.Response(
                  '[{"id":1,"title":"Restaurant","description":"Order a meal."}]',
                  200,
                );
              }
              expect(request.headers['authorization'], 'Bearer test-token');
              if (request.url.path.endsWith('/session')) {
                expect(request.body, isNot(contains('user_id')));
                return ++createAttempts == 1
                    ? http.Response('{}', 503)
                    : http.Response('{"id":1}', 200);
              }
              return ++chatAttempts == 1
                  ? http.Response('{}', 503)
                  : http.Response.bytes(
                      utf8.encode('{"ai_reply":"はい、どうぞ。"}'), 200, headers: {
                      'content-type': 'application/json; charset=utf-8'
                    });
            }));
  });
}
