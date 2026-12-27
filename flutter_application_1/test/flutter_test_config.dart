import 'dart:async';

import 'package:flutter_application_1/core/network/auth_headers.dart';

/// Tests run without Firebase, so every test file starts signed in.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugIdToken = () async => 'test-token';
  await testMain();
}
