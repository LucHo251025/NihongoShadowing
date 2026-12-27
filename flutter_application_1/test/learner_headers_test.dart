import 'dart:convert';

import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/features/curriculum/services/achievement_api.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';
import 'package:flutter_application_1/features/dictionary/services/dictionary_service.dart';
import 'package:flutter_application_1/features/roadmap/services/progress_service.dart';
import 'package:flutter_application_1/features/roadmap/services/roadmap_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => debugIdToken = null);

  test('Learning requests carry the sign-in, never a bare user id', () async {
    SharedPreferences.setMockInitialValues({});
    debugIdToken = () async => 'token';
    final sent = <http.Request>[];
    await http.runWithClient(() async {
      final api = HttpCurriculumApi(uid: 'alice');
      await UserPrefsService().getLevel('alice');
      await UserPrefsService().saveLevel('alice', 'N5');
      await loadAchievements('alice');
      await loadRoadmapLessons('N5');
      await api.progress();
      await api.acknowledge('flashcards');
      await api.recordStudyTime('event', 5);
      await ProgressService.getAllProgress();
      await ProgressService.markFlashcardDone(1);
    }, () {
      return MockClient((request) async {
        sent.add(request);
        final list = request.url.path.endsWith('/achievements') ||
            request.url.path.endsWith('/units') ||
            request.url.path == '/progress/';
        return http.Response(jsonEncode(list ? [] : {}), 200);
      });
    });
    expect(sent, hasLength(9));
    for (final request in sent) {
      expect(request.headers['Authorization'], 'Bearer token',
          reason: '${request.url}');
      expect(request.headers.containsKey('X-Firebase-UID'), isFalse);
    }
  });

  test('Dictionary requests carry the sign-in', () async {
    debugIdToken = () async => 'token';
    final sent = <String?>[];
    await http.runWithClient(() async {
      // The replies do not matter here, only the request headers.
      await expectLater(DictionaryService.search('hon'), throwsException);
      await expectLater(DictionaryService.fetchKanjiDetail('x'), throwsException);
      await expectLater(
          DictionaryService.search('hon', token: 'team'), throwsException);
    }, () {
      return MockClient((request) async {
        sent.add(request.headers['Authorization']);
        return http.Response('', 503);
      });
    });
    expect(sent, ['Bearer token', 'Bearer token', 'Bearer team']);
  });

  test('Without a sign-in nothing is sent', () async {
    debugIdToken = () async => null;
    await http.runWithClient(() async {
      await expectLater(loadRoadmapLessons('N5'), throwsStateError);
    }, () => MockClient((request) async => fail('sent ${request.url}')));
  });
}
