import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_controls.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the end handle stops at the nine-minute video duration',
      (tester) async {
    PracticeRange selected = (start: 0, end: 450);
    final events = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          return YoutubePracticeRangePicker(
            duration: 540,
            range: selected,
            onChangeStart: () => events.add('start'),
            onChanged: (range) {
              events.add('change');
              setState(() => selected = range);
            },
            onChangeEnd: () => events.add('end'),
            onConfirm: () {},
          );
        }),
      ),
    ));

    final slider = find.byType(RangeSlider);
    expect(tester.widget<RangeSlider>(slider).max, 540);
    expect(find.text('Đoạn luyện 00:00–07:30 · Video 09:00'), findsOneWidget);

    final rect = tester.getRect(slider);
    await tester.dragFrom(
      Offset(rect.left + rect.width * 450 / 540, rect.center.dy),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();

    expect(selected.end, 540);
    expect(events.take(2), ['start', 'change']);
    expect(events.where((event) => event == 'start'), hasLength(1));
    expect(events.last, 'end');
    expect(find.text('Đoạn luyện 00:00–09:00 · Video 09:00'), findsOneWidget);
  });

  testWidgets('a range with equal endpoints cannot be confirmed',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: YoutubePracticeRangePicker(
          duration: 540,
          range: (start: 10, end: 10),
          onChanged: (_) {},
          onConfirm: () {},
        ),
      ),
    ));

    final confirm = find.widgetWithText(FilledButton, 'Xác nhận đoạn');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('either handle keeps the clip within ten minutes until confirmed',
      (tester) async {
    const duration = 1200.0;
    PracticeRange selected = (start: 300, end: 600);
    PracticeRange? confirmed;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          return YoutubePracticeRangePicker(
            duration: duration,
            range: selected,
            onChanged: (range) => setState(() => selected = range),
            onConfirm: () => confirmed = selected,
          );
        }),
      ),
    ));

    final rect = tester.getRect(find.byType(RangeSlider));
    await tester.dragFrom(rect.center, const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(selected, (start: 300.0, end: 900.0));

    await tester.dragFrom(
      Offset(rect.left + rect.width / 4, rect.center.dy),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(selected, (start: 300.0, end: 900.0));
    expect(confirmed, isNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận đoạn'));
    expect(confirmed, (start: 300.0, end: 900.0));
  });
}
