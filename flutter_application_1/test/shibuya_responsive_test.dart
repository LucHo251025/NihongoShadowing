import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_service.dart';
import 'package:flutter_application_1/features/roleplay/screens/roleplay_chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final (title, cover, size, keyboard, scale) in [
    ('Yuki', 'roleplay_cafe.jpg', const Size(280, 540), 0.0, 1.3),
    ('Yamada', 'roleplay_interview.jpg', const Size(320, 640), 0.0, 1.0),
    ('Sato', null, const Size(390, 844), 0.0, 1.0),
    ('Haru', null, const Size(844, 390), 0.0, 1.0),
    ('Yuki', 'roleplay_cafe.jpg', const Size(844, 390), 220.0, 1.0),
    ('Yamada', 'roleplay_interview.jpg', const Size(1024, 768), 0.0, 1.0),
  ]) {
    testWidgets('Shared Roleplay layout is usable for $title on $size',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: EdgeInsets.only(bottom: keyboard),
            ),
            child: child!,
          ),
          home: RoleplayChatScreen(
            title: title,
            description: 'Roleplay scenario',
            mode: 'keigo',
            coverAsset: cover,
            roleplayService: RoleplayService(getIdToken: () async => 'test'),
          ),
        ));
        await tester.pumpAndSettle();
        final input = find.byType(TextField);
        expect(input.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(input).readOnly, isFalse);
        expect(find.byTooltip('Nói bằng tiếng Nhật').hitTestable(),
            findsOneWidget);
        expect(find.byTooltip('Gửi câu trả lời').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
          () => MockClient((request) async => request.method == 'GET'
              ? http.Response('[]', 200)
              : http.Response('{"id":1}', 200)));
    });
  }
}
