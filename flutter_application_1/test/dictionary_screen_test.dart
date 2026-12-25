import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Dictionary says when a search finds nothing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: DictionaryScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Tìm kiếm gần đây'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy kết quả cho "zzzz"'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
      expect(find.text('zzzz'), findsNothing);
    },
        () => MockClient((_) async => http.Response(
            '{"keyword":"zzzz","total":0,"page":1,"entries":[]}', 200)));
  });
}
