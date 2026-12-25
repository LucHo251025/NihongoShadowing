import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/curriculum/presentation/exercise_input.dart';
import 'package:flutter_application_1/features/curriculum/presentation/japanese_text.dart';

void main() {
  testWidgets('Japanese quiz choices keep a short furigana word on one line',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(260, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 130,
            child: FuriganaScope(
              texts: const {
                '玄': [
                  {'text': '玄', 'reading': 'げん'},
                ],
                '関': [
                  {'text': '関', 'reading': 'かん'},
                ],
              },
              child: ExerciseInput(
                question: {
                  'type': 'multiple_choice_cloze',
                  'options': [
                    {'id': 'd', 'text': '玄関'},
                  ],
                },
                controller: controller,
                enabled: true,
                onChanged: (_) {},
                onSubmit: () {},
              ),
            ),
          ),
        ),
      ),
    ));

    final firstKanji = tester.getRect(find.text('玄'));
    final secondKanji = tester.getRect(find.text('関'));
    expect(firstKanji.top, closeTo(secondKanji.top, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Word pieces leave room between the reading and the border',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FuriganaScope(
          texts: const {
            '学校': [
              {'text': '学校', 'reading': 'がっこう'},
            ],
          },
          child: ExerciseInput(
            question: const {
              'type': 'star_order',
              'star_index': 0,
              'options': [
                {'id': 'a', 'text': '学校'},
                {'id': 'b', 'text': 'へ'},
              ],
            },
            controller: controller,
            enabled: true,
            onChanged: (_) {},
            onSubmit: () {},
          ),
        ),
      ),
    ));

    final button = tester.getRect(find.ancestor(
        of: find.text('学校'), matching: find.byType(OutlinedButton)));
    expect(tester.getRect(find.text('がっこう')).top - button.top,
        greaterThanOrEqualTo(6));
    expect(button.bottom - tester.getRect(find.text('学校')).bottom,
        greaterThanOrEqualTo(6));
  });

  testWidgets('Answer slots share one size when a long piece wraps',
      (tester) async {
    final controller = TextEditingController(text: '["a","b"]');
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: ExerciseInput(
              question: const {
                'type': 'star_order',
                'star_index': 0,
                'options': [
                  {'id': 'a', 'text': '歌ったりします'},
                  {'id': 'b', 'text': 'と'},
                  {'id': 'c', 'text': '友達'},
                  {'id': 'd', 'text': 'は'},
                ],
              },
              controller: controller,
              enabled: true,
              onChanged: (_) {},
              onSubmit: () {},
            ),
          ),
        ),
      ),
    ));

    final slots = find.byType(OutlinedButton);
    final first = tester.getSize(slots.at(0));
    expect(first.height, greaterThan(55));
    for (var index = 1; index < 4; index++) {
      expect(tester.getSize(slots.at(index)), first);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Choices are lettered by position and answered by id',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? answer;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExerciseInput(
          question: const {
            'type': 'multiple_choice_cloze',
            'options': [
              {'id': 'c', 'text': 'か'},
              {'id': 'a', 'text': 'さ'},
            ],
          },
          controller: controller,
          enabled: true,
          onChanged: (value) => answer = value,
          onSubmit: () {},
        ),
      ),
    ));
    expect(find.text('C'), findsNothing);
    expect(tester.getTopLeft(find.text('A')).dy,
        lessThan(tester.getTopLeft(find.text('B')).dy));
    await tester.tap(find.text('A'));
    expect(answer, 'c');
  });
}
