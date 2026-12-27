import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/presentation/components/page_frame.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('The page keeps its state when the sidebar comes and goes',
      (tester) async {
    late EdgeInsets pagePadding;
    Future<void> pump(double leftInset) => tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
                padding: EdgeInsets.only(top: 24, bottom: 90)),
            child: PageFrame(
              leftInset: leftInset,
              background: Colors.white,
              child: Builder(builder: (context) {
                pagePadding = MediaQuery.paddingOf(context);
                return const Scaffold(body: TextField());
              }),
            ),
          ),
        ));

    await pump(0);
    await tester.enterText(find.byType(TextField), 'こんにちは');
    expect(pagePadding, const EdgeInsets.only(top: 24, bottom: 90));
    expect(tester.getTopLeft(find.byType(Scaffold)), Offset.zero);

    await pump(200);
    expect(find.text('こんにちは'), findsOneWidget);
    expect(pagePadding, EdgeInsets.zero);
    expect(tester.getTopLeft(find.byType(Scaffold)), const Offset(200, 24));

    await pump(0);
    expect(find.text('こんにちは'), findsOneWidget);
  });
}
