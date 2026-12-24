/// The two buttons on every reminder alarm (medicine-reminder.service.ts:8-10, :765-770). Hindi only, as in the PWA.
const reminderActionTypeId = 'VDA_MEDICINE_REMINDER_ACTIONS';
const reminderActionTaken = 'TAKEN';
const reminderActionSnooze = 'SNOOZE';
const reminderActionTakenTitle = 'ले ली';
const reminderActionSnoozeTitle = 'बाद में याद दिलाएँ';

/// One medicine reminder alarm (medicine-reminder.service.ts:813-825, :1014-1020).
class ReminderAlarm {
  const ReminderAlarm({
    required this.id,
    required this.title,
    required this.body,
    required this.patientId,
    required this.reminderId,
    required this.scheduledTime,
    this.dailyHour,
    this.dailyMinute,
    this.at,
  });

  final int id;
  final String title;
  final String body;
  final String patientId;
  final String reminderId;

  /// The dose time `HH:MM` this alarm is for. A snooze keeps the original dose time.
  final String scheduledTime;

  /// Set for a daily alarm: repeats every day at this phone-clock time.
  final int? dailyHour;
  final int? dailyMinute;

  /// Set for a one-time alarm (a snooze).
  final DateTime? at;
}

/// An alarm waiting on the phone, with the patient it belongs to.
class PendingReminderAlarm {
  const PendingReminderAlarm({required this.id, this.patientId});

  final int id;
  final String? patientId;
}

/// A tap on a reminder alarm (the PWA's `localNotificationActionPerformed`, :773-785), with the alarm's `extra`.
class ReminderAlarmResponse {
  const ReminderAlarmResponse({
    required this.actionId,
    required this.patientId,
    required this.reminderId,
    required this.scheduledTime,
  });

  /// [reminderActionTaken], [reminderActionSnooze], or null for a tap on the alarm itself.
  final String? actionId;
  final String patientId;
  final String reminderId;
  final String scheduledTime;
}

/// The phone's notification system, as the reminder service needs it. Everything is inexact: the PWA never
/// uses exact alarms (checklist 8.8).
abstract class ReminderNotifications {
  /// False where the phone cannot show reminders (the PWA's web build). Reminders are still saved, the
  /// permission shows as `unavailable`, and nothing is scheduled (medicine-reminder.service.ts:788-792).
  bool get supported;

  Future<bool> isPermissionGranted();

  /// Asks the patient. True when notifications are allowed afterwards.
  Future<bool> requestPermission();

  Future<void> cancel(List<int> ids);

  Future<void> schedule(List<ReminderAlarm> alarms);

  Future<List<PendingReminderAlarm>> pending();

  /// Prepares the reminder channel and the alarm buttons, then reports each tap on an alarm, including the tap
  /// that opened the app (:761-786). Returns a function that stops the reports.
  Future<void Function()> listen(void Function(ReminderAlarmResponse response) onResponse);
}

/// Where the phone cannot show alarms (the web preview, and tests): behaves like the PWA's web build.
class UnsupportedReminderNotifications implements ReminderNotifications {
  const UnsupportedReminderNotifications();

  @override
  bool get supported => false;

  @override
  Future<bool> isPermissionGranted() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> cancel(List<int> ids) async {}

  @override
  Future<void> schedule(List<ReminderAlarm> alarms) async {}

  @override
  Future<List<PendingReminderAlarm>> pending() async => const [];

  @override
  Future<void Function()> listen(void Function(ReminderAlarmResponse response) onResponse) async => () {};
}
