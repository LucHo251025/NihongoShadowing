import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/admin_gate.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Only an account the server accepts sees the admin pages',
      (tester) async {
    final account = StreamController<String?>();
    addTearDown(account.close);
    Object? failure = const AdminApiException(403, 'no');
    var checks = 0;
    await tester.pumpWidget(MaterialApp(
      home: AdminGate(
        account: account.stream,
        checkAccess: () async {
          checks++;
          if (failure != null) throw failure;
        },
        child: const Text('ADMIN'),
      ),
    ));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    account.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(checks, 0);

    account.add('learner');
    await tester.pumpAndSettle();
    expect(find.text('Bạn không có quyền quản trị'), findsOneWidget);
    expect(find.text('ADMIN'), findsNothing);

    failure = TimeoutException('offline');
    account.add('boss');
    await tester.pumpAndSettle();
    expect(find.text('Chưa kết nối được máy chủ'), findsOneWidget);

    failure = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('ADMIN'), findsOneWidget);
    expect(checks, 3);

    account.add(null);
    await tester.pumpAndSettle();
    expect(find.text('ADMIN'), findsNothing);
  });

  test('Every admin request carries the sign-in token', () async {
    final sent = <http.BaseRequest>[];
    await http.runWithClient(() async {
      final api = AdminApiService(getIdToken: () async => 'token');
      await api.fetchOverview();
      await api.createLesson({});
      await api.updateLesson(1, {});
      await api.deleteLesson(1);
      await api.setSegmentTopicCategories(1, [2]);
      await api.createSegmentsBulk([{}]);
      await api.uploadFile([1], 'a.mp3');
    }, () {
      return MockClient((request) async {
        sent.add(request);
        return http.Response(
            jsonEncode(
                request.url.path.endsWith('/bulk') ? [] : {'url': '/a.mp3'}),
            200);
      });
    });
    expect(sent, hasLength(7));
    for (final request in sent) {
      expect(request.headers['Authorization'], 'Bearer token',
          reason: '${request.method} ${request.url}');
    }
  });

  test('A refusal keeps its status and message', () async {
    await http.runWithClient(() async {
      final api = AdminApiService(getIdToken: () async => null);
      await expectLater(
          api.fetchOverview(),
          throwsA(isA<AdminApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.message, 'message', 'sign in')));
    }, () {
      return MockClient((request) async {
        expect(request.headers.containsKey('Authorization'), isFalse);
        return http.Response(jsonEncode({'detail': 'sign in'}), 401);
      });
    });
  });
}
