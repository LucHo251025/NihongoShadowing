import 'dart:convert';

import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'curriculum_api.dart';

class ReviewQuestion {
  final String unitId;
  final String unitTitle;
  final Map<String, dynamic> question;

  /// Readings above the kanji, as sent by the server.
  final Map<String, dynamic> furigana;

  const ReviewQuestion({
    required this.unitId,
    required this.unitTitle,
    required this.question,
    this.furigana = const {},
  });

  factory ReviewQuestion.fromJson(Map<String, dynamic> json) => ReviewQuestion(
        unitId: json['unit_id'] as String,
        unitTitle: json['unit_title_vi'] as String? ?? '',
        question: Map<String, dynamic>.from(json['question'] as Map),
        furigana: Map<String, dynamic>.from(
            (json['furigana'] as Map?)?['texts'] as Map? ?? const {}),
      );
}

class DailyReview {
  /// Every question that is due, which can be more than [questions].
  final int total;
  final DateTime? nextDueAt;
  final List<ReviewQuestion> questions;

  const DailyReview(
      {required this.total, this.nextDueAt, this.questions = const []});

  factory DailyReview.fromJson(Map<String, dynamic> json) => DailyReview(
        total: json['total'] as int,
        nextDueAt: DateTime.tryParse('${json['next_due_at']}')?.toLocal(),
        questions: [
          for (final entry in json['questions'] as List)
            ReviewQuestion.fromJson(Map<String, dynamic>.from(entry as Map)),
        ],
      );
}

/// What was learnt before and is due today, over all lessons.
class DailyReviewApi {
  final String uid;
  const DailyReviewApi(this.uid);

  Future<DailyReview> load({int limit = 20}) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/curriculum/reviews/due?limit=$limit'),
      headers: await learnerHeaders(),
    );
    if (response.statusCode != 200) {
      throw CurriculumApiException(
          response.statusCode,
          response.statusCode == 401 || response.statusCode == 403
              ? 'Vui lòng đăng nhập lại.'
              : 'Không tải được phần ôn tập. Vui lòng thử lại.');
    }
    return DailyReview.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
  }

  /// Only the number of due questions.
  Future<int> count() async => (await load(limit: 0)).total;

  Future<Map<String, dynamic>> answer(
          String unitId, Map<String, dynamic> body) =>
      HttpCurriculumApi(uid: uid, unitId: unitId).submit(body, review: true);
}
