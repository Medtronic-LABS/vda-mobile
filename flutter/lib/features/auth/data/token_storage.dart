import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

/// Saves the login on the phone (PWA `authTokenStorage`, vda-mobile/src/services/auth-token-storage.ts).
///
/// - Phone: the full credentials JSON, encrypted (Android Keystore / iOS Keychain).
/// - Web: only the short-lived access token, never the refresh token (same rule as the PWA, line 30-33).
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'vda_auth_token';
  final FlutterSecureStorage _storage;

  Future<StoredCredentials?> getCredentials() async {
    final value = await _storage.read(key: _key);
    if (value == null || value.isEmpty) return null;
    try {
      final parsed = jsonDecode(value);
      if (parsed is Map<String, dynamic> && parsed['accessToken'] is String) {
        return StoredCredentials.fromJson(parsed);
      }
    } catch (_) {
      // Older builds stored the access token directly.
    }
    return StoredCredentials(accessToken: value);
  }

  Future<void> setCredentials(StoredCredentials credentials) async {
    final value = kIsWeb ? credentials.accessToken : jsonEncode(credentials.toJson());
    await _storage.write(key: _key, value: value);
  }

  Future<void> remove() => _storage.delete(key: _key);
}
