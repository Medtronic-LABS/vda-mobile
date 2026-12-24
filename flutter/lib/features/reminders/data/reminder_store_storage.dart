import 'package:shared_preferences/shared_preferences.dart';

/// Where the reminder store is saved: one JSON text under the PWA's key `medicine-reminder-store-v1`
/// (medicine-reminder.service.ts:6-7, :540-543). Not encrypted, as in the PWA (checklist 8.2).
///
/// The PWA also puts the key in the Capacitor Preferences group `VDA_Medicine_Reminders`; Flutter has no groups,
/// and the group changes nothing a patient can see.
class ReminderStoreStorage {
  const ReminderStoreStorage();

  static const key = 'medicine-reminder-store-v1';

  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(key);

  Future<void> write(String value) async => (await SharedPreferences.getInstance()).setString(key, value);
}
