import 'package:sehat_saathi/core/storage/patient_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the phone remembers about the patient's prescription status, under the PWA's keys (App.tsx:507-543):
/// - `vda-prescription-status:<userId>`: the last status seen, as `<id>:<status>:<updatedAt>`, so each health-worker
///   decision is announced only once;
/// - `vda-prescription-notice:<userId>`: the decision notice, shown again on the next start until dismissed.
///
/// Logout removes both through [PatientCache].
class PrescriptionStatusStore {
  Future<String?> readCursor(String userId) async =>
      (await SharedPreferences.getInstance()).getString(PatientCache.prescriptionStatusKey(userId));

  Future<void> saveCursor(String userId, String cursor) async =>
      (await SharedPreferences.getInstance()).setString(PatientCache.prescriptionStatusKey(userId), cursor);

  Future<String?> readNotice(String userId) async =>
      (await SharedPreferences.getInstance()).getString(PatientCache.prescriptionNoticeKey(userId));

  Future<void> saveNotice(String userId, String notice) async =>
      (await SharedPreferences.getInstance()).setString(PatientCache.prescriptionNoticeKey(userId), notice);

  Future<void> removeNotice(String userId) async =>
      (await SharedPreferences.getInstance()).remove(PatientCache.prescriptionNoticeKey(userId));
}
