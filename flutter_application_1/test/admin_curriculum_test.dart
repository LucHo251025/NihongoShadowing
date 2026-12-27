import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/pages/admin_curriculum_page.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/pages/admin_dashboard_page.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/pages/admin_items_page.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _unit(String id, String level, String title, String state) =>
    {
      'unit_id': id,
      'title_vi': title,
      'objective_vi': null,
      'level': level,
      'state': state,
      'vocab': 28,
      'kanji': 4,
      'grammar': 3,
      'exercises': 35,
    };

Map<String, dynamic> _item(int number, {String? vietnamese}) => {
      'item_id': 'vocab:$number',
      'unit_id': 'n5-u001',
      'kind': 'vocab',
      'level': 'N5',
      'text': '東$number',
      'reading': 'ひがし',
      'meaning_vi': vietnamese,
      'meaning_en': 'east',
      'example': null,
    };

final _units = [
  _unit('n5-u001', 'N5', 'Giới thiệu bản thân', 'open'),
  _unit('n5-u002', 'N5', 'Đồ vật', 'open'),
  _unit('n3-u001', 'N3', 'Cách dùng わけ', 'draft'),
];

Future<void> _pump(WidgetTester tester, Widget page, List<Uri> requests,
    {Size size = const Size(1000, 760)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(24), child: page)),
    ));
    await tester.pumpAndSettle();
  }, () => _client(requests));
}

MockClient _client(List<Uri> requests) => MockClient((request) async {
      requests.add(request.url);
      final query = request.url.queryParameters;
      final offset = int.parse(query['offset'] ?? '0');
      final Object body = switch (request.url.path) {
        '/admin/curriculum' => {
            'levels': [
              for (final (level, open) in [('N5', 26), ('N4', 0)])
                {
                  'level': level,
                  'units': 100,
                  'open': open,
                  'vocab': 700,
                  'kanji': 80,
                  'grammar': 60,
                  'exercises': 900,
                },
            ],
            'units': _units,
          },
        '/admin/overview' => {
            'counts': {'scenarios': 4, 'sessions': 15}
          },
        '/segment-topics/' => [],
        '/admin/curriculum/units/n5-u002' => {
            'unit': _units[1],
            'items': [_item(1, vietnamese: 'phía đông')],
            'exercises': [
              for (final used in [true, false])
                {
                  'exercise_id': 'q$used',
                  'stage': 'vocab_test',
                  'prompt': 'Chọn từ $used',
                  'sentence_ja': null,
                  'options': ['西', '東'],
                  'answers': ['東'],
                  'explanation_vi': null,
                  'in_use': used,
                },
            ],
          },
        _ => {
            'total': 60,
            'items': [
              for (var i = offset; i < (offset == 0 ? 50 : 60); i++) _item(i),
            ],
          },
      };
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    });

void main() {
  Future<String?> token() async => 'token';

  testWidgets('The overview shows the numbers of the real roadmap',
      (tester) async {
    for (final size in const [Size(1000, 760), Size(420, 700)]) {
      await _pump(
          tester,
          AdminDashboardPage(
              key: ValueKey(size), api: AdminApiService(getIdToken: token)),
          [],
          size: size);
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.text('26 / 200'), findsOneWidget);
      expect(find.text('1400'), findsOneWidget);
      expect(find.text('N4'), findsOneWidget);
    }
  });

  testWidgets('A unit opens with its words, questions and answers',
      (tester) async {
    final requests = <Uri>[];
    await http.runWithClient(() async {
      await _pump(
          tester,
          AdminCurriculumPage(api: AdminApiService(getIdToken: token)),
          requests);
      expect(find.text('Giới thiệu bản thân'), findsOneWidget);
      expect(find.text('Cách dùng わけ'), findsNothing);
      await tester.tap(find.text('N3'));
      await tester.pumpAndSettle();
      expect(find.text('Cách dùng わけ'), findsOneWidget);
      expect(find.text('Bản nháp'), findsOneWidget);

      await tester.tap(find.text('Tất cả'));
      await tester.enterText(find.byType(TextField), 'đồ vật');
      await tester.pumpAndSettle();
      expect(find.text('Giới thiệu bản thân'), findsNothing);
      await tester.tap(find.text('Đồ vật'));
      await tester.pumpAndSettle();
      expect(find.text('phía đông'), findsOneWidget);
      await tester.tap(find.text('Câu hỏi (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Đáp án: 東'), findsNWidgets(2));
      expect(find.text('Không còn dùng'), findsOneWidget);

      // The search is still written in the box when it still applies.
      await tester.tap(find.text('Về danh sách chặng'));
      await tester.pumpAndSettle();
      expect(find.text('đồ vật'), findsOneWidget);
      expect(find.text('Giới thiệu bản thân'), findsNothing);
    }, () => _client(requests));
  });

  testWidgets('Words are searched once typing stops and shown by page',
      (tester) async {
    final requests = <Uri>[];
    await http.runWithClient(() async {
      await _pump(tester,
          AdminItemsPage(api: AdminApiService(getIdToken: token)), requests);
      expect(find.text('1–50 trong 60 mục'), findsOneWidget);
      expect(find.text('Chưa có tiếng Việt'), findsWidgets);
      await tester.tap(find.byTooltip('Trang sau'));
      await tester.pumpAndSettle();
      expect(find.text('51–60 trong 60 mục'), findsOneWidget);

      requests.clear();
      await tester.enterText(find.byType(TextField), 'ひ');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'ひが');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(requests.single.queryParameters,
          {'q': 'ひが', 'offset': '0', 'limit': '50'});
      expect(find.text('1–50 trong 60 mục'), findsOneWidget);
    }, () => _client(requests));
  });
}
