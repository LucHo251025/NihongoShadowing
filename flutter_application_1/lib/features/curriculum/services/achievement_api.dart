import 'dart:convert';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;

Future<List<Map<String, dynamic>>> loadAchievements(String uid) async {
  final response = await http.get(
    Uri.parse('${ApiConfig.baseUrl}/curriculum/achievements'),
    headers: await learnerHeaders(),
  );
  if (response.statusCode != 200) {
    throw StateError('Chưa tải được huy chương.');
  }
  return (jsonDecode(utf8.decode(response.bodyBytes)) as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();
}
