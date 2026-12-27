import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/presentation/components/furigana_text.dart';
import 'package:flutter_application_1/features/shadowing/presentation/components/topic_cover.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

  testWidgets('the reading is shown only above kanji', (tester) async {
    await show(tester,
        const FuriganaText(text: '水をください。', furigana: 'みずをください。'));
    expect(find.text('みずをください。'), findsOneWidget);
    expect(find.text('水をください。'), findsOneWidget);

    await show(tester,
        const FuriganaText(text: 'カードでいいですか。', furigana: 'カードでいいですか。'));
    expect(find.text('カードでいいですか。'), findsOneWidget);
  });

  testWidgets('a topic without a picture gets one that fits', (tester) async {
    for (final (title, icon) in [
      ('Chào hỏi cơ bản', Icons.waving_hand_rounded),
      ('Hỏi giờ và lịch hẹn', Icons.schedule_rounded),
      ('Ở quán ramen', Icons.ramen_dining_rounded),
      ('Gọi món ở nhà hàng', Icons.restaurant_rounded),
      ('Chủ đề khác', Icons.record_voice_over_rounded),
    ]) {
      await show(tester,
          SizedBox(height: 100, width: 320, child: TopicCover(title: title)));
      expect(find.byIcon(icon), findsOneWidget, reason: title);
    }
  });
}
