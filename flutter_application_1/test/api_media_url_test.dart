import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('relative uploads and legacy LAN upload origins use the API origin', () {
    const path = '/static/uploads/39ce10cf74784148ad458adcda331d43.jpg';
    expect(ApiConfig.mediaUrl(path), '${ApiConfig.baseUrl}$path');
    expect(ApiConfig.mediaUrl('http://192.168.1.199:8000$path?size=large'),
        '${ApiConfig.baseUrl}$path?size=large');
  });

  test('external images and non-upload URLs keep their origin', () {
    for (final url in [
      'https://example.com/static/uploads/photo.jpg',
      'http://192.168.1.199:8000/elsewhere/photo.jpg',
      'https://192.168.1.199/static/uploads/photo.jpg',
    ]) {
      expect(ApiConfig.mediaUrl(url), url);
    }
  });
}
