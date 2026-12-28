import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/pages/admin_segments_page.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/pages/admin_topics_page.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _topic = {
  'id': 9101,
  'title': 'Chào hỏi cơ bản',
  'level': 'N5',
  'categories': [],
  'segments': [
    {'id': 1, 'kanji_content': 'こんにちは。'},
    {'id': 2, 'kanji_content': 'はじめまして。'},
  ],
};

Future<void> _pump(
  WidgetTester tester,
  Widget Function(AdminApiService) page,
  List<http.BaseRequest> requests, {
  Size size = const Size(1000, 760),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: page(AdminApiService(getIdToken: () async => 't'))),
    ));
    await tester.pumpAndSettle();
  }, () => MockClient((request) async {
        requests.add(request);
        final body = request.url.path == '/segment-topics/' ? [_topic] : [];
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }));
}

void main() {
  testWidgets('lists the topics learners see, not the old empty table',
      (tester) async {
    final requests = <http.BaseRequest>[];
    await _pump(tester, (api) => AdminTopicsPage(api: api), requests);

    expect(find.text('1 chủ đề'), findsOneWidget);
    expect(find.text('Chào hỏi cơ bản'), findsOneWidget);
    expect(find.text('こんにちは。'), findsOneWidget);
    expect(requests.map((r) => r.url.path), isNot(contains('/shadowing/topics/')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('warns that deleting a topic deletes its sentences',
      (tester) async {
    final requests = <http.BaseRequest>[];
    await _pump(tester, (api) => AdminTopicsPage(api: api), requests);

    await tester.tap(find.byTooltip('Xóa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 câu trong chủ đề sẽ bị xóa hẳn'), findsOneWidget);

    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.method != 'GET'), isEmpty);
  });

  testWidgets('topics are no longer repeated under segments', (tester) async {
    await _pump(tester, (api) => AdminSegmentsPage(api: api), []);
    expect(find.byType(Tab), findsNWidgets(2));
    expect(find.text('Chủ đề Shadowing'), findsNothing);
  });
}
