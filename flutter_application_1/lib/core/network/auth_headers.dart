import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Replaces the signed-in user's token in tests.
@visibleForTesting
Future<String?> Function()? debugIdToken;

/// Headers for a request about the signed-in learner. The server reads who the
/// learner is from the token, so a user id is never sent on its own.
Future<Map<String, String>> learnerHeaders({bool json = false}) async {
  final token = await (debugIdToken?.call() ??
      FirebaseAuth.instance.currentUser?.getIdToken());
  if (token == null || token.isEmpty) {
    throw StateError('Vui lòng đăng nhập lại.');
  }
  return {
    'Authorization': 'Bearer $token',
    if (json) 'Content-Type': 'application/json',
  };
}
