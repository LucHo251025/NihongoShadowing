import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/kana_lesson.dart';

void main() {
  testWidgets('Kana lesson switches scripts and explains sound rules before practice', (tester) async {
    var completed = false;
    var spoken = '';
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: KanaLesson(unit: const {
        'kana_groups': [
          {'script': 'Hiragana', 'characters': ['あ'], 'romaji': ['a']},
          {'script': 'Katakana', 'characters': ['ア'], 'romaji': ['a']},
        ],
        'kana_extras': [],
        'kana_rules': [{'title': 'Âm ngắt っ・ッ', 'text': 'きって đọc kitte.'}],
        'assessment_note_vi': 'Làm quen nhận diện chữ.',
      }, onComplete: () => completed = true, onSpeak: (text) => spoken = text),
    ))));
    expect(find.text('あ'), findsOneWidget);
    await tester.tap(find.text('あ'));
    expect(spoken, 'あ');
    await tester.tap(find.text('Katakana'));
    await tester.pumpAndSettle();
    expect(find.text('ア'), findsOneWidget);
    expect(find.text('あ'), findsNothing);
    await tester.tap(find.text('Quy tắc'));
    await tester.pumpAndSettle();
    expect(find.text('Âm ngắt っ・ッ'), findsOneWidget);
    await tester.ensureVisible(find.text('Luyện nhận diện chữ'));
    await tester.tap(find.text('Luyện nhận diện chữ'));
    expect(completed, isTrue);
  });
}
