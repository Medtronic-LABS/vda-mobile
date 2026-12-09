import 'package:sehat_saathi/core/storage/patient_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers each patient's conversation session, under the PWA's key `vda-active-session:<userId>`
/// (App.tsx:249). The id is reused with no check until the server says it expired (KNOWN ISSUE #16, copied).
/// Logout removes it through [PatientCache].
class SessionStore {
  static String _key(String userId) => PatientCache.activeSessionKey(userId);

  Future<String?> read(String userId) async => (await SharedPreferences.getInstance()).getString(_key(userId));

  Future<void> save(String userId, String sessionId) async =>
      (await SharedPreferences.getInstance()).setString(_key(userId), sessionId);

  Future<void> remove(String userId) async => (await SharedPreferences.getInstance()).remove(_key(userId));
}
