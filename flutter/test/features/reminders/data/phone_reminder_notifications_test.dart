import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/reminders/data/phone_reminder_notifications.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

// The Android side of the alarm package is replaced by a recorder, so these tests check what the app asks Android to
// do: the PWA's channel, buttons, timing and `extra` (medicine-reminder.service.ts:761-827, :1014-1020).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pluginChannel = MethodChannel('dexterous.com/flutter/local_notifications');
  const timezoneChannel = MethodChannel('flutter_timezone');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late Map<String, Object?>? launchDetails;
  late List<Map<String, Object?>> pendingOnPhone;
  late bool enabled;

  MethodCall call(String method) => calls.singleWhere((c) => c.method == method);
  List<MethodCall> callsOf(String method) => calls.where((c) => c.method == method).toList();

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    launchDetails = null;
    pendingOnPhone = [];
    enabled = true;
    messenger.setMockMethodCallHandler(pluginChannel, (methodCall) async {
      calls.add(methodCall);
      return switch (methodCall.method) {
        'initialize' => true,
        'getNotificationAppLaunchDetails' => launchDetails,
        'areNotificationsEnabled' => enabled,
        'requestNotificationsPermission' => true,
        'pendingNotificationRequests' => pendingOnPhone,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(timezoneChannel, (_) async => 'Asia/Kolkata');
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(pluginChannel, null);
    messenger.setMockMethodCallHandler(timezoneChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  /// Android reports a tap, as the package's native side does.
  Future<void> androidTap({String? actionId, required Object? payload}) async {
    final message = const StandardMethodCodec().encodeMethodCall(
      MethodCall('didReceiveNotificationResponse', {
        'notificationId': 7,
        'actionId': actionId,
        'payload': payload,
        'notificationResponseType': actionId == null ? 0 : 1,
      }),
    );
    await messenger.handlePlatformMessage(pluginChannel.name, message, (_) {});
  }

  String extra(String patientId) =>
      jsonEncode({'patientId': patientId, 'reminderId': 'rec-1:1:rec-1-0', 'scheduledTime': '08:00'});

  test('sets up once: the small icon and the PWA channel (:764)', () async {
    final alarms = PhoneReminderNotifications();
    await alarms.isPermissionGranted();
    await alarms.pending();
    expect(callsOf('initialize'), hasLength(1));
    expect((call('initialize').arguments as Map)['defaultIcon'], 'ic_stat_medicine');
    final channel = call('createNotificationChannel').arguments as Map;
    expect(channel['id'], 'vda-medicine-reminders');
    expect(channel['name'], 'Medicine reminders');
    expect(channel['description'], 'VDA medicine reminder notifications');
    expect(channel['importance'], 4);
    expect(channel['playSound'], isTrue);
    expect(channel['enableVibration'], isTrue);
  });

  test('a daily alarm repeats at the phone-clock time, inexact while idle, with the two Hindi buttons', () async {
    final alarms = PhoneReminderNotifications();
    await alarms.schedule([
      const ReminderAlarm(
        id: 42,
        title: 'दवा लेने का समय',
        body: 'Amlodipine लेने का समय हो गया है।',
        patientId: 'user-1',
        reminderId: 'rec-1:1:rec-1-0',
        scheduledTime: '08:00',
        dailyHour: 8,
        dailyMinute: 0,
      ),
    ]);
    final args = call('zonedSchedule').arguments as Map;
    expect(args['id'], 42);
    expect(args['title'], 'दवा लेने का समय');
    expect(args['body'], 'Amlodipine लेने का समय हो गया है।');
    expect(jsonDecode(args['payload'] as String), {
      'patientId': 'user-1',
      'reminderId': 'rec-1:1:rec-1-0',
      'scheduledTime': '08:00',
    });
    expect(args['timeZoneName'], 'Asia/Kolkata');
    expect((args['scheduledDateTime'] as String).substring(11), '08:00:00');
    expect(args['matchDateTimeComponents'], DateTimeComponents.time.index);
    final android = args['platformSpecifics'] as Map;
    expect(android['scheduleMode'], 'inexactAllowWhileIdle');
    expect(android['channelId'], 'vda-medicine-reminders');
    expect(android['visibility'], NotificationVisibility.public.index);
    expect(
      [for (final action in android['actions'] as List) (action['id'], action['title'])],
      [('TAKEN', 'ले ली'), ('SNOOZE', 'बाद में याद दिलाएँ')],
    );
    expect([for (final action in android['actions'] as List) action['showsUserInterface']], [true, true]);
  });

  test('a snooze is one inexact alarm at its time', () async {
    final alarms = PhoneReminderNotifications();
    final at = DateTime.now().add(const Duration(minutes: 15));
    await alarms.schedule([
      ReminderAlarm(
        id: 43,
        title: 'दवा लेने का समय',
        body: 'Amlodipine लेने की याद दिला रहे हैं।',
        patientId: 'user-1',
        reminderId: 'rec-1:1:rec-1-0',
        scheduledTime: '08:00',
        at: at,
      ),
    ]);
    final args = call('zonedSchedule').arguments as Map;
    expect(args.containsKey('matchDateTimeComponents'), isFalse);
    expect((args['platformSpecifics'] as Map)['scheduleMode'], 'inexact');
    expect(DateTime.parse(args['scheduledDateTimeISO8601'] as String).isAtSameMomentAs(at), isTrue);
  });

  test('cancel, pending (with each alarm\'s patient) and permission go to Android', () async {
    final alarms = PhoneReminderNotifications();
    pendingOnPhone = [
      {'id': 1, 'title': 't', 'body': 'b', 'payload': extra('user-1')},
      {'id': 2, 'title': 't', 'body': 'b', 'payload': ''},
    ];
    final pending = await alarms.pending();
    expect([for (final alarm in pending) (alarm.id, alarm.patientId)], [(1, 'user-1'), (2, null)]);

    await alarms.cancel([1, 2]);
    expect([for (final c in callsOf('cancel')) (c.arguments as Map)['id']], [1, 2]);

    enabled = false;
    expect(await alarms.isPermissionGranted(), isFalse);
    expect(await alarms.requestPermission(), isTrue);
  });

  test('a tap on a button reaches the listener with the alarm\'s extra; a tap on the alarm has no action', () async {
    final alarms = PhoneReminderNotifications();
    final taps = <ReminderAlarmResponse>[];
    final stop = await alarms.listen(taps.add);

    await androidTap(actionId: 'TAKEN', payload: extra('user-1'));
    await androidTap(payload: extra('user-1'));
    expect(
      [for (final tap in taps) (tap.actionId, tap.patientId, tap.reminderId, tap.scheduledTime)],
      [('TAKEN', 'user-1', 'rec-1:1:rec-1-0', '08:00'), (null, 'user-1', 'rec-1:1:rec-1-0', '08:00')],
    );

    stop();
    await androidTap(actionId: 'SNOOZE', payload: extra('user-1'));
    expect(taps, hasLength(2), reason: 'nobody listens any more');
  });

  test('the tap that opened the app waits for the first listener (after sign-in), and comes once', () async {
    launchDetails = {
      'notificationLaunchedApp': true,
      'notificationResponse': {
        'notificationId': 7,
        'actionId': 'TAKEN',
        'payload': extra('user-1'),
        'notificationResponseType': 1,
      },
    };
    final alarms = PhoneReminderNotifications();
    await alarms.pending(); // the app starts; nobody is signed in yet
    final first = <ReminderAlarmResponse>[];
    await alarms.listen(first.add);
    expect(first.single.actionId, 'TAKEN');
    final second = <ReminderAlarmResponse>[];
    await alarms.listen(second.add);
    expect(second, isEmpty);
  });

  test('an alarm with a broken extra still reports, with empty fields (the service ignores it)', () async {
    final alarms = PhoneReminderNotifications();
    final taps = <ReminderAlarmResponse>[];
    await alarms.listen(taps.add);
    await androidTap(actionId: 'TAKEN', payload: 'not json');
    expect([for (final tap in taps) (tap.patientId, tap.reminderId, tap.scheduledTime)], [('', '', '')]);
  });

  group('nextDailyTime (the PWA plugin\'s schedule.on)', () {
    setUpAll(tz_data.initializeTimeZones);

    test('today when the time is still ahead, else tomorrow', () {
      final india = tz.getLocation('Asia/Kolkata');
      final now = tz.TZDateTime(india, 2026, 12, 31, 9, 30);
      expect(nextDailyTime(now, 21, 0), tz.TZDateTime(india, 2026, 12, 31, 21));
      expect(nextDailyTime(now, 8, 0), tz.TZDateTime(india, 2027, 1, 1, 8));
      expect(nextDailyTime(now, 9, 30), tz.TZDateTime(india, 2027, 1, 1, 9, 30), reason: 'now is not ahead');
    });
  });
}
