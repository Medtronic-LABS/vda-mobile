import 'package:flutter/foundation.dart';

/// App configuration.
///
/// The backend base URL follows the same rule as the PWA (vda-mobile/src/services/api.ts:35):
/// use API_BASE_URL when given; in development, default to the local backend;
/// in a release build with no value, the backend counts as "not configured".
///
/// Set it at build/run time:  flutter run --dart-define=API_BASE_URL=https://example.org
class AppConfig {
  AppConfig._();

  static const String _fromEnvironment = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    final value = _fromEnvironment.isNotEmpty ? _fromEnvironment : (kDebugMode ? _developmentDefault : '');
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  /// The Android emulator reaches the laptop's localhost through 10.0.2.2
  /// (same hosts the PWA's debug network config allows).
  static String get _developmentDefault {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:3000';
    return 'http://localhost:3000';
  }
}
