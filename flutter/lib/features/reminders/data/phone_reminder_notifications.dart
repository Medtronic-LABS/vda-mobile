import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// The reminder channel, as the PWA creates it (medicine-reminder.service.ts:764): high importance, shown on the
/// lock screen, default sound, vibration on.
const reminderChannelId = 'vda-medicine-reminders';
const _channelName = 'Medicine reminders';
const _channelDescription = 'VDA medicine reminder notifications';

/// The small icon in the status bar (`android/app/src/main/res/drawable/ic_stat_medicine.xml`).
const reminderNotificationIcon = 'ic_stat_medicine';

/// Both buttons open the app before the tap is handled, as the PWA's notification plugin does.
const _reminderDetails = NotificationDetails(
  android: AndroidNotificationDetails(
    reminderChannelId,
    _channelName,
    channelDescription: _channelDescription,
    importance: Importance.high,
    visibility: NotificationVisibility.public,
    actions: [
      AndroidNotificationAction(reminderActionTaken, reminderActionTakenTitle, showsUserInterface: true),
      AndroidNotificationAction(reminderActionSnooze, reminderActionSnoozeTitle, showsUserInterface: true),
    ],
  ),
);

/// Medicine reminder alarms on an Android phone (`@capacitor/local-notifications` in the PWA).
///
/// - Daily alarms repeat at the phone's clock time and may come a little late, also while the phone sleeps
///   (`allowWhileIdle`, inexact: the PWA never uses exact alarms). KNOWN ISSUE #11 (copied): phone time, while the
///   day records use India time.
/// - A snooze is one inexact alarm.
/// - Each alarm carries `{patientId, reminderId, scheduledTime}`, like the PWA's `extra`.
/// - After a reboot the package's boot receiver puts the alarms back; the app also checks at sign-in.
class PhoneReminderNotifications implements ReminderNotifications {
  PhoneReminderNotifications({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _ready;
  final List<void Function(ReminderAlarmResponse response)> _listeners = [];

  /// A tap that came while nobody listened (for example the tap that opened the app before sign-in). Kept until
  /// the next listener, as the PWA's plugin keeps it (`retainUntilConsumed`).
  ReminderAlarmResponse? _retained;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  bool get supported => true;

  Future<void> _ensureReady() => _ready ??= _setUp();

  Future<void> _setUp() async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(await _phoneTimeZone());
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings(reminderNotificationIcon)),
      onDidReceiveNotificationResponse: _onResponse,
    );
    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        reminderChannelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      ),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && response != null) _onResponse(response);
  }

  /// The phone's time zone. If the phone does not say, India time (all patients are in India).
  static Future<tz.Location> _phoneTimeZone() async {
    try {
      return tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier);
    } catch (_) {
      return tz.getLocation('Asia/Kolkata');
    }
  }

  void _onResponse(NotificationResponse response) {
    if (response.notificationResponseType == NotificationResponseType.notificationDismissed) return;
    final extra = _extraOf(response.payload);
    final alarm = ReminderAlarmResponse(
      actionId: response.notificationResponseType == NotificationResponseType.selectedNotificationAction
          ? response.actionId
          : null,
      patientId: extra['patientId'] ?? '',
      reminderId: extra['reminderId'] ?? '',
      scheduledTime: extra['scheduledTime'] ?? '',
    );
    if (_listeners.isEmpty) {
      _retained = alarm;
      return;
    }
    for (final listener in [..._listeners]) {
      listener(alarm);
    }
  }

  static Map<String, String> _extraOf(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<bool> isPermissionGranted() async {
    await _ensureReady();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    await _ensureReady();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> cancel(List<int> ids) async {
    await _ensureReady();
    for (final id in ids) {
      await _plugin.cancel(id: id);
    }
  }

  @override
  Future<void> schedule(List<ReminderAlarm> alarms) async {
    await _ensureReady();
    for (final alarm in alarms) {
      final payload = jsonEncode({
        'patientId': alarm.patientId,
        'reminderId': alarm.reminderId,
        'scheduledTime': alarm.scheduledTime,
      });
      final at = alarm.at;
      final hour = alarm.dailyHour;
      final minute = alarm.dailyMinute;
      if (at != null) {
        await _plugin.zonedSchedule(
          id: alarm.id,
          title: alarm.title,
          body: alarm.body,
          payload: payload,
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: _reminderDetails,
          androidScheduleMode: AndroidScheduleMode.inexact,
        );
      } else if (hour != null && minute != null) {
        await _plugin.zonedSchedule(
          id: alarm.id,
          title: alarm.title,
          body: alarm.body,
          payload: payload,
          scheduledDate: nextDailyTime(tz.TZDateTime.now(tz.local), hour, minute),
          notificationDetails: _reminderDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }
    }
  }

  @override
  Future<List<PendingReminderAlarm>> pending() async {
    await _ensureReady();
    return [
      for (final request in await _plugin.pendingNotificationRequests())
        PendingReminderAlarm(id: request.id, patientId: _extraOf(request.payload)['patientId']),
    ];
  }

  @override
  Future<void Function()> listen(void Function(ReminderAlarmResponse response) onResponse) async {
    await _ensureReady();
    _listeners.add(onResponse);
    final retained = _retained;
    _retained = null;
    if (retained != null) onResponse(retained);
    return () => _listeners.remove(onResponse);
  }
}

/// The next time the clock shows [hour]:[minute]: today if that is still ahead, else tomorrow (the PWA plugin's
/// `schedule.on`).
tz.TZDateTime nextDailyTime(tz.TZDateTime now, int hour, int minute) {
  var next = tz.TZDateTime(now.location, now.year, now.month, now.day, hour, minute);
  if (!next.isAfter(now)) next = tz.TZDateTime(now.location, now.year, now.month, now.day + 1, hour, minute);
  return next;
}
