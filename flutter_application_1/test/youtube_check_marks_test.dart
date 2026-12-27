import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, CheckMarks marks) =>
      tester.pumpWidget(MaterialApp(
          home: Scaffold(body: YoutubeCheckMarksView(marks: marks))));

  List<String> underlined(WidgetTester tester) {
    final found = <String>[];
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        if (span is TextSpan &&
            span.style?.decoration == TextDecoration.underline) {
          found.add(span.text!);
        }
        return true;
      });
    }
    return found;
  }

  testWidgets('underlines only the parts that differ', (tester) async {
    await show(tester, (
      reference: [
        (text: '学校', correct: false),
        (text: 'へ行きます。', correct: true),
      ],
      recognized: [
        (text: '病院', correct: false),
        (text: 'へ行きます。', correct: true),
      ],
    ));
    expect(underlined(tester), ['学校', '病院']);
    expect(find.textContaining('đọc khác câu gốc'), findsOneWidget);
  });

  testWidgets('says so when the whole sentence matches', (tester) async {
    await show(tester, (
      reference: [(text: 'はい。', correct: true)],
      recognized: [(text: 'はい', correct: true)],
    ));
    expect(underlined(tester), isEmpty);
    expect(find.text('Bạn đọc khớp cả câu.'), findsOneWidget);
  });

  test('ignores marks it cannot read', () {
    expect(checkMarksFromJson({}), isNull);
    expect(
      checkMarksFromJson({
        'reference_marks': [
          {'text': 'はい'}
        ],
        'recognized_marks': [
          {'text': 'はい', 'correct': true}
        ],
      }),
      isNull,
    );
  });
}
