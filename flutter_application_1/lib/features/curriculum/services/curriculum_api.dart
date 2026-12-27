import 'dart:convert';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;

abstract class CurriculumApi {
  Future<Map<String, dynamic>> unit();
  Future<Map<String, dynamic>> progress();
  Future<List<dynamic>> reviews();
  Future<List<dynamic>> mistakes();
  Future<Map<String, dynamic>> questions(String stage);
  Future<void> acknowledge(String stage);
  Future<void> confirmKana();
  Future<void> retry(String stage);
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body,
      {bool review = false});
}

class CurriculumApiException implements Exception {
  final int status;
  final String message;
  const CurriculumApiException(this.status, this.message);
  @override
  String toString() => message;
}

abstract interface class FlashcardMarkApi {
  Future<List<String>> setFlashcardMark(String itemId, bool needsReview);
}

abstract interface class MistakeMarkApi {
  Future<List<String>> setMistakeMark(String exerciseId, bool marked);
}

abstract interface class StudyTimeApi {
  Future<void> recordStudyTime(String eventId, int seconds);
}

class HttpCurriculumApi implements CurriculumApi, FlashcardMarkApi, MistakeMarkApi, StudyTimeApi {
  final String uid;
  final String unitId;
  HttpCurriculumApi({required this.uid, this.unitId = 'n5-u001'});

  @override
  Future<void> recordStudyTime(String eventId, int seconds) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/curriculum/study-time'),
      headers: await learnerHeaders(json: true),
      body: jsonEncode({'event_id': eventId, 'seconds': seconds}),
    );
    if (response.statusCode != 200) {
      throw CurriculumApiException(response.statusCode, 'Không lưu được thời gian học.');
    }
  }

  Future<dynamic> _request(String path,
      {bool post = false, Map<String, dynamic>? body}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/curriculum/units/$unitId$path');
    final headers = await learnerHeaders(json: true);
    final response = post
        ? await http.post(uri,
            headers: headers, body: body == null ? null : jsonEncode(body))
        : await http.get(uri, headers: headers);
    if (response.statusCode != 200) {
      throw CurriculumApiException(
          response.statusCode,
          switch (response.statusCode) {
            404 => 'Chưa có unit trên máy chủ. Hãy nhập dữ liệu unit 1 trước.',
            409 => 'Tiến độ đã thay đổi. Tải lại bài để tiếp tục.',
            401 || 403 => 'Vui lòng đăng nhập lại.',
            _ =>
              'Không thể tải bài (${response.statusCode}). Vui lòng thử lại.',
          });
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  @override
  Future<Map<String, dynamic>> unit() async =>
      Map<String, dynamic>.from(await _request(''));
  @override
  Future<List<String>> setFlashcardMark(String itemId, bool needsReview) async {
    final result = await _request('/flashcard-mark', post: true,
        body: {'item_id': itemId, 'needs_review': needsReview});
    return (result['flashcard_marks'] as List).cast<String>();
  }
  @override
  Future<List<String>> setMistakeMark(String exerciseId, bool marked) async {
    final result = await _request('/mistake-mark', post: true,
        body: {'exercise_id': exerciseId, 'marked': marked});
    return (result['mistake_marks'] as List).cast<String>();
  }
  @override
  Future<Map<String, dynamic>> progress() async =>
      Map<String, dynamic>.from(await _request('/progress'));
  @override
  Future<List<dynamic>> reviews() async =>
      List<dynamic>.from(await _request('/reviews'));
  @override
  Future<List<dynamic>> mistakes() async =>
      List<dynamic>.from(await _request('/mistakes'));
  @override
  Future<Map<String, dynamic>> questions(String stage) async =>
      Map<String, dynamic>.from(await _request('/stages/$stage/questions'));
  @override
  Future<void> acknowledge(String stage) async {
    await _request('/stages/$stage/complete', post: true);
  }

  @override
  Future<void> confirmKana() async {
    await _request('/prerequisites', post: true, body: {'kana_ready': true});
  }

  @override
  Future<void> retry(String stage) async {
    await _request('/stages/$stage/retry', post: true);
  }

  @override
  Future<Map<String, dynamic>> submit(Map<String, dynamic> body,
          {bool review = false}) async =>
      Map<String, dynamic>.from(await _request(
          review ? '/reviews/answers' : '/answers',
          post: true,
          body: body));
}
