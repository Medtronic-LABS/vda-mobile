import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Once, on the first start of this app version: the earlier version's own medicine alarms are cancelled and its
/// reminder and prescription data on the phone removed. The reminders now come from the server, so nothing may
/// ring twice, and no medicine list is kept on the phone any more.
///
/// A failure leaves the "done" mark unset, so the next start tries again.
class OldRemindersCleanup {
  OldRemindersCleanup({Future<void> Function()? cancelPhoneAlarms})
    : _cancelPhoneAlarms = cancelPhoneAlarms ?? _cancelWithPlugin;

  /// Set once the clean-up has run.
  static const doneKey = 'vda-old-reminders-cleared';

  /// The earlier version's reminder store (`medicine-reminder-store-v1`, the PWA's key).
  static const reminderStoreKey = 'medicine-reminder-store-v1';

  /// The earlier version's per-patient prescription status and notice (`vda-prescription-status:<id>`, ...).
  static const oldKeyPrefixes = ['vda-prescription-status:', 'vda-prescription-notice:'];

  /// The earlier version's Android notification channel.
  static const oldChannelId = 'vda-medicine-reminders';

  final Future<void> Function() _cancelPhoneAlarms;

  /// True when the clean-up ran now; false when it had already run.
  Future<bool> run() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(doneKey) ?? false) return false;
    await _cancelPhoneAlarms();
    await preferences.remove(reminderStoreKey);
    for (final key in preferences.getKeys().toList()) {
      if (oldKeyPrefixes.any(key.startsWith)) await preferences.remove(key);
    }
    await preferences.setBool(doneKey, true);
    return true;
  }

  /// Every scheduled and shown notification of this app, then the old channel.
  static Future<void> _cancelWithPlugin() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_medicine')),
    );
    await plugin.cancelAll();
    await plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.deleteNotificationChannel(channelId: oldChannelId);
  }
}
