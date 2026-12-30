import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/ai_limit_message.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;

class RoleplayRequestException implements Exception {
  final int statusCode;
  final int? retryAfterSeconds;
  final String? limitMessage;

  RoleplayRequestException(this.statusCode,
      {this.retryAfterSeconds, this.limitMessage});

  factory RoleplayRequestException.fromResponse(http.Response response) {
    return RoleplayRequestException(
      response.statusCode,
      retryAfterSeconds: int.tryParse(response.headers['retry-after'] ?? ''),
      limitMessage: aiLimitMessage(response),
    );
  }
}

class RoleplayService {
  final Future<String?> Function() _getIdToken;

  RoleplayService({Future<String?> Function()? getIdToken})
      : _getIdToken = getIdToken ?? _currentUserToken;

  static Future<String?> _currentUserToken() async {
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  Future<Map<String, String>> _sessionHeaders() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw RoleplayRequestException(401);
    }
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static String get baseUrl => '${ApiConfig.baseUrl}/roleplay';

  static Future<List<int>> fetchVoice(String text) async {
    final response = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/tts/sample'),
          headers: await learnerHeaders(json: true),
          body: jsonEncode(
              {'text': text, 'speed': 0.9, 'voice_gender': 'female'}),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200 ||
        response.bodyBytes.isEmpty ||
        !(response.headers['content-type'] ?? '').startsWith('audio/')) {
      throw RoleplayRequestException.fromResponse(response);
    }
    return response.bodyBytes;
  }

  Future<int> getOrCreateScenario(String title, String description) async {
    final existingResponse = await http.get(
      Uri.parse('$baseUrl/scenarios'),
      headers: {'Content-Type': 'application/json'},
    );
    if (existingResponse.statusCode == 200) {
      final scenarios = jsonDecode(existingResponse.body) as List<dynamic>;
      for (final rawScenario in scenarios) {
        if (rawScenario is Map<String, dynamic> &&
            rawScenario['title'] == title &&
            rawScenario['description'] == description) {
          return rawScenario['id'] as int;
        }
      }
    }

    final response = await http.post(
      Uri.parse('$baseUrl/scenarios'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'title': title,
        'description': description,
      }),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body)['id'];
    } else {
      throw Exception('Failed to create scenario');
    }
  }

  Future<int> createSession(int scenarioId, String mode) async {
    final response = await http.post(
      Uri.parse('$baseUrl/session'),
      headers: await _sessionHeaders(),
      body: jsonEncode({
        'scenario_id': scenarioId,
        'mode': mode,
      }),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body)['id'];
    } else {
      throw RoleplayRequestException.fromResponse(response);
    }
  }

  Future<Map<String, dynamic>> chatWithAI(
    int sessionId,
    String message, {
    String conversationStyle = 'learning',
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/chat'),
      headers: await _sessionHeaders(),
      body: jsonEncode({
        'session_id': sessionId,
        'message': message,
        'conversation_style': conversationStyle,
      }),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw RoleplayRequestException.fromResponse(response);
    }
  }

  /// Feedback on the whole conversation; the server keeps it for later visits.
  Future<Map<String, dynamic>> reviewSession(int sessionId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/session/$sessionId/review'),
      headers: await _sessionHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw RoleplayRequestException.fromResponse(response);
    }
  }

  Future<List<Map<String, dynamic>>> getChatHistory() async {
    final response = await http.get(
      Uri.parse('$baseUrl/history'),
      headers: await _sessionHeaders(),
    );

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.cast<Map<String, dynamic>>();
    } else {
      throw RoleplayRequestException.fromResponse(response);
    }
  }

  Future<Map<String, dynamic>> getChatHistoryDetail(
    int sessionId,
  ) async {
    final response = await http.get(
      Uri.parse('$baseUrl/history/$sessionId'),
      headers: await _sessionHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw RoleplayRequestException.fromResponse(response);
    }
  }
}
