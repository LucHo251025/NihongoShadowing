import 'dart:convert';

import 'package:http/http.dart' as http;

/// The server's explanation when today's AI turns are used up, else null.
String? aiLimitMessage(http.Response response) {
  if (response.statusCode != 429) return null;
  try {
    final detail = jsonDecode(utf8.decode(response.bodyBytes))['detail'];
    if (detail is String) return detail;
  } catch (_) {}
  return 'Bạn đã dùng hết lượt AI hôm nay. Hãy quay lại vào ngày mai.';
}
