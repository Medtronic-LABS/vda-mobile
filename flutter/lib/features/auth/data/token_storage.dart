import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

/// Saves the sign-in token on the phone, encrypted (Android Keystore / iOS Keychain), under the PWA's key
/// (vda-mobile/src/services/auth-token-storage.ts). The web preview keeps the bare token.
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
