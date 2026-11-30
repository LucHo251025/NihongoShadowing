import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/japanese_text.dart';

void main() {
  const text = '学生は情報を読みます。';
  Widget app(Map<String, dynamic> texts, {double scale = 1, double width = 390}) =>
      MaterialApp(home: MediaQuery(data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: Center(child: SizedBox(width: width, child:
          FuriganaScope(texts: texts, child: const JapaneseText(text, style: TextStyle(fontSize: 22))))))));

  testWidgets('Ruby appears above the word while basic N5 words remain plain in N3', (tester) async {
    await tester.pumpWidget(app({text: [
      {'text':'学生は'}, {'text':'情報','reading':'じょうほう','level':'N3'}, {'text':'を読みます。'},
    ]}));
    expect(find.text('じょうほう'), findsOneWidget);
    expect(find.text('がくせい'), findsNothing);
    expect(find.text('よ'), findsNothing);
    final reading = tester.getRect(find.text('じょうほう'));
    final word = tester.getRect(find.text('情報'));
    expect(reading.bottom, lessThanOrEqualTo(word.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('N5 readings wrap at narrow width with large text', (tester) async {
    await tester.pumpWidget(app({text: [
      {'text':'学生','reading':'がくせい'}, {'text':'は'},
      {'text':'情報','reading':'じょうほう'}, {'text':'を'},
      {'text':'読','reading':'よ'}, {'text':'みます。'},
    ]}, scale: 1.6, width: 220));
    expect(find.text('がくせい'), findsOneWidget);
    expect(find.text('よ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Explicit plain annotations prevent hints on a lower-level word', (tester) async {
    await tester.pumpWidget(app({text:[{'text':text}], '学生':[{'text':'学生','reading':'がくせい'}]}));
    expect(find.text(text), findsOneWidget);
    expect(find.text('がくせい'), findsNothing);
  });

  testWidgets('Kanji and surrounding kana share the same baseline at different text scales', (tester) async {
    const sentence = 'あの人は（　）です。';
    for (final scale in [1.0, 1.6]) {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: Center(child: SizedBox(width: 600,
          child: FuriganaScope(texts: const {sentence: [
            {'text':'あの'}, {'text':'人','reading':'ひと','level':'N5'}, {'text':'は（　）です。'},
          ]}, child: const JapaneseText(sentence, style: TextStyle(fontSize: 30, height: 1.3))),
        ))))));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(JapaneseText), matching: find.byType(RichText)).first);
      final word = tester.renderObject<RenderParagraph>(find.text('人'));
      final lineBaseline = paragraph.localToGlobal(Offset(0,
          paragraph.getDryBaseline(paragraph.constraints, TextBaseline.alphabetic)!)).dy;
      final wordBaseline = word.localToGlobal(Offset(0,
          word.getDryBaseline(word.constraints, TextBaseline.alphabetic)!)).dy;
      expect(wordBaseline, closeTo(lineBaseline, .5));
      expect(tester.getRect(find.text('人')).height, closeTo(30 * 1.3 * scale, 1));
      expect(tester.getRect(find.text('ひと')).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('人')).top));
      expect(tester.takeException(), isNull);
    }
  });
}
