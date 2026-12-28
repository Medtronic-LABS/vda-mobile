import 'package:sehat_saathi/core/storage/patient_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on the phone that a CHO has approved the patient's prescription (`vda-rx-approved:<userId>`), so an
/// approved patient is not locked out of the app when the phone is offline at start. Only this flag is kept, never
/// the prescription. Logout removes it through [PatientCache].
class RxApprovalStore {
  const RxApprovalStore();

  Future<bool> read(String userId) async =>
      (await SharedPreferences.getInstance()).getString(PatientCache.rxApprovedKey(userId)) == '1';

  Future<void> save(String userId) async =>
      (await SharedPreferences.getInstance()).setString(PatientCache.rxApprovedKey(userId), '1');

  Future<void> remove(String userId) async =>
      (await SharedPreferences.getInstance()).remove(PatientCache.rxApprovedKey(userId));
}
