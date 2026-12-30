import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/curriculum/presentation/curriculum_screen.dart';
import 'package:flutter_application_1/features/curriculum/presentation/daily_review_screen.dart';
import 'package:flutter_application_1/features/curriculum/services/curriculum_api.dart';
import 'package:flutter_application_1/features/curriculum/services/daily_review_api.dart';

Future<void> openCurriculumUnit(
    BuildContext context, String uid, String unitId) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => CurriculumScreen(
        api: HttpCurriculumApi(uid: uid, unitId: unitId),
      ),
    ),
  );
}

Future<void> openDailyReview(BuildContext context, String uid) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => DailyReviewScreen(
        api: DailyReviewApi(uid),
        timeApi: HttpCurriculumApi(uid: uid),
      ),
    ),
  );
}
