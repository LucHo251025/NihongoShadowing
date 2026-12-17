import 'package:flutter/foundation.dart';

class ApiConfig {
  // Đặt true nếu bạn dùng điện thoại thật, false nếu dùng Emulator
  static const bool _usePhysicalDevice = false;
  static const String _physicalDeviceIp = '172.20.10.6';
  static const int _port = 8000;
  static const String _configuredBaseUrl =
      String.fromEnvironment('API_BASE_URL');

  static String mediaUrl(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return '';
    final url = Uri.tryParse(raw);
    if (url == null) return raw;
    final backend = Uri.parse(baseUrl);
    if (!url.hasScheme && !url.hasAuthority) {
      return backend.resolveUri(url).toString();
    }
    // Uploads saved by earlier app versions can contain the old local server IP.
    if ((url.scheme == 'http' || url.scheme == 'https') &&
        url.port == _port &&
        _isLocalMediaHost(url.host) &&
        url.path.startsWith('/static/uploads/')) {
      return url.replace(
        scheme: backend.scheme,
        host: backend.host,
        port: backend.port,
        userInfo: '',
      ).toString();
    }
    return raw;
  }

  static bool _isLocalMediaHost(String host) {
    if (host == 'localhost' || host == '::1') return true;
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((n) => n == null || n < 0 || n > 255)) {
      return false;
    }
    return parts[0] == 127 || parts[0] == 10 ||
        (parts[0] == 192 && parts[1] == 168) ||
        (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31);
  }

  static String get baseUrl {
    final configuredUrl = _configuredBaseUrl.trim();
    if (configuredUrl.isNotEmpty) {
      return configuredUrl.replaceFirst(RegExp(r'/+$'), '');
    }

    if (kIsWeb) return 'http://127.0.0.1:$_port';

    if (defaultTargetPlatform == TargetPlatform.android) {
      if (_usePhysicalDevice) {
        return 'http://$_physicalDeviceIp:$_port';
      } else {
        // 10.0.2.2 là địa chỉ IP đặc biệt để Android Emulator truy cập localhost của máy tính
        return 'http://10.0.2.2:$_port';
      }
    }

    return 'http://127.0.0.1:$_port';
  }
}
