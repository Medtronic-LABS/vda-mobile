import 'package:shared_preferences/shared_preferences.dart';

/// Per-patient data cached on the phone (not credentials), under the PWA's key names.
///
/// Logout and switching to another account remove it, as the PWA does (auth.service.ts:140-146, 164-168).
/// Each removal failure is ignored: a stale cache must never leave a patient looking signed in.
class PatientCache {
  const PatientCache();

  /// The patient's conversation session id (App.tsx:249).
  static String activeSessionKey(String userId) => 'vda-active-session:$userId';

  /// The last prescription upload status and its notice (App.tsx; used by the prescription feature).
  static String prescriptionStatusKey(String userId) => 'vda-prescription-status:$userId';
  static String prescriptionNoticeKey(String userId) => 'vda-prescription-notice:$userId';

  /// The village the patient chose for directions (not in the PWA). Only the village, never a GPS point.
  static String directionsVillageKey(String userId) => 'vda-directions-village:$userId';

  /// "1" once a CHO has approved the patient's prescription (not in the PWA), so an approved patient is not locked
  /// out of the app when the phone is offline at start.
  static String rxApprovedKey(String userId) => 'vda-rx-approved:$userId';

  Future<void> clear(String userId) async {
    for (final key in [
      activeSessionKey(userId),
      prescriptionStatusKey(userId),
      prescriptionNoticeKey(userId),
      directionsVillageKey(userId),
      rxApprovedKey(userId),
    ]) {
      try {
        await (await SharedPreferences.getInstance()).remove(key);
      } catch (_) {
        // Ignored, as in the PWA (`.catch(() => undefined)`).
      }
    }
  }
}
