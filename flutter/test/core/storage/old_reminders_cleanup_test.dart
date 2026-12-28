import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/storage/old_reminders_cleanup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late int cancels;
  Object? cancelError;

  OldRemindersCleanup cleanup() => OldRemindersCleanup(
    cancelPhoneAlarms: () async {
      cancels++;
      if (cancelError case final error?) throw error;
    },
  );

  setUp(() {
    cancels = 0;
    cancelError = null;
  });

  test('cancels the old alarms and removes the old reminder and prescription data, keeping everything else', () async {
    SharedPreferences.setMockInitialValues({
      'medicine-reminder-store-v1': '{"reminders":[]}',
      'vda-prescription-status:user-1': '{}',
      'vda-prescription-notice:user-1': 'Approved',
      'vda-prescription-status:user-2': '{}',
      'vda-active-session:user-1': 'session-1',
      'vda-rx-approved:user-1': '1',
      'vda-auto-voice': 'on',
    });
    expect(await cleanup().run(), isTrue);
    expect(cancels, 1);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), {
      'vda-active-session:user-1',
      'vda-rx-approved:user-1',
      'vda-auto-voice',
      OldRemindersCleanup.doneKey,
    });
  });

  test('runs only once', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await cleanup().run(), isTrue);
    expect(await cleanup().run(), isFalse);
    expect(cancels, 1);
  });

  test('when the alarms cannot be cancelled, nothing is marked done, so the next start tries again', () async {
    SharedPreferences.setMockInitialValues({'medicine-reminder-store-v1': '{}'});
    cancelError = Exception('notifications unavailable');
    await expectLater(cleanup().run(), throwsException);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool(OldRemindersCleanup.doneKey), isNull);
    expect(preferences.containsKey('medicine-reminder-store-v1'), isTrue);

    cancelError = null;
    expect(await cleanup().run(), isTrue);
    expect(preferences.containsKey('medicine-reminder-store-v1'), isFalse);
  });
}
