import 'package:flutter/foundation.dart';

/// API endpoint constants and environment-aware base URL resolution.
class ApiConstants {
  ApiConstants._();

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get defaultBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) {
      return _envApiBaseUrl;
    }
    if (kIsWeb) {
      final host = Uri.base.host.toLowerCase();
      if (host.isNotEmpty && host != 'localhost' && host != '127.0.0.1') {
        return '${Uri.base.origin}/api/v1';
      }
    }
    return 'http://127.0.0.1:8000/api/v1';
  }

  static const String health = '/health';
  static const String authRegister = '/auth/register';
  static const String authLogin = '/auth/login';
  static const String authDemoLogin = '/auth/demo-login';
  static const String authMe = '/auth/me';

  static const String subjects = '/subjects';
  static const String lessons = '/lessons';
  static const String teacher = '/teacher';
  static const String whiteboard = '/whiteboard';
  static const String voice = '/voice';
  static const String documents = '/documents';
  static const String quizzes = '/quizzes';
  static const String progress = '/progress';
}
