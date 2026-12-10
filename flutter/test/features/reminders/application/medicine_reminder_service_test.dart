import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminder_service.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_rules.dart';

import '../../../helpers/test_fakes.dart';

const patient = 'user-1';

void main() {
  late MemoryReminderStoreStorage storage;
  late FakeReminderNotifications alarms;
  late DateTime now;
  late int ids;

  MedicineReminderService service({FakeReminderNotifications? notifications}) => MedicineReminderService(
    storage: storage,
    notifications: notifications ?? alarms,
    now: () => now,
    newId: () => 'id-${ids++}',
  );

  setUp(() {
    storage = MemoryReminderStoreStorage();
    alarms = FakeReminderNotifications();
    // 09:00 in India.
    now = DateTime.utc(2026, 12, 9, 3, 30);
    ids = 0;
  });

  PrescriptionReminderDraft verifiedDraft({
    String id = 'rec-1',
    int planRevision = 1,
    bool allConfirmed = true,
    List<List<String>> times = const [
      ['08:00'],
      ['09:00', '21:00'],
    ],
  }) {
    final draft = draftFromRecord(
      patient,
      verifiedPlan(
        id: id,
        planRevision: planRevision,
        medications: [
          verifiedMedicine('Amlodipine'),
          verifiedMedicine('Metformin', frequency: 'twice daily', confidence: allConfirmed ? 'HIGH' : 'LOW'),
        ],
      ),
      'draft-$id',
      now,
    );
    // The patient's chosen times.
    return draft.copyWith(
      medicines: [for (var i = 0; i < draft.medicines.length; i++) draft.medicines[i].copyWith(times: times[i])],
    );
  }

  Future<MedicineReminderSnapshot> saveAndConfirm(
    MedicineReminderService reminders,
    PrescriptionReminderDraft draft,
  ) async {
    await reminders.saveExtractedPrescription(draft);
    return reminders.confirmDraft(draft);
  }

  Map<String, dynamic> storedPatient() =>
      (jsonDecode(storage.value!) as Map<String, dynamic>)['patients'][patient] as Map<String, dynamic>;

  group('saving prescriptions', () {
    test('an upload is PROCESSING, then EXTRACTION_FAILED when it fails', () async {
      final reminders = service();
      await reminders.beginPrescriptionProcessing(patient);
      var saved = storedPatient()['prescriptions'] as List;
      expect(saved.single['status'], 'PROCESSING');
      expect(saved.single['verificationStatus'], 'UNVERIFIED');
      expect(saved.single['processedAt'], '2026-12-09T03:30:00.000Z');

      await reminders.markPrescriptionExtractionFailed(patient);
      saved = storedPatient()['prescriptions'] as List;
      expect(saved.single['status'], 'EXTRACTION_FAILED');
    });

    test('a saved upload replaces the PROCESSING record', () async {
      final reminders = service();
      await reminders.beginPrescriptionProcessing(patient);
      final pending = draftFromRecord(
        patient,
        const PrescriptionRecord(
          id: 'rec-1',
          extractionStatus: 'EXTRACTED',
          verificationStatus: 'PENDING_VERIFICATION',
        ),
        'draft',
        now,
      );
      final snapshot = await reminders.saveExtractedPrescription(pending);
      final saved = storedPatient()['prescriptions'] as List;
      expect(saved.single['id'], 'rec-1');
      expect(saved.single['status'], 'REVIEW_REQUIRED', reason: 'an unverified upload is saved for review');
      expect(snapshot.activePrescription, isNull);
    });

    test('a verified plan with every medicine confirmed becomes the active prescription', () async {
      final snapshot = await service().saveExtractedPrescription(verifiedDraft());
      expect(snapshot.activePrescription?.id, 'rec-1');
      expect(snapshot.activePrescription?.status, 'VERIFIED');
      expect(snapshot.activePrescription?.medicines.map((m) => m.medicineName), ['Amlodipine', 'Metformin']);
      expect(snapshot.reminders, isEmpty, reason: 'no reminders until the patient sets them');
    });

    test('KNOWN ISSUE #8 (copied): one unconfirmed medicine keeps the whole prescription inactive', () async {
      final snapshot = await service().saveExtractedPrescription(verifiedDraft(allConfirmed: false));
      expect(snapshot.activePrescription, isNull);
    });

    test('a newer verified plan replaces the old one: old reminders off, old alarms cancelled', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final oldIds = {...alarms.scheduled.keys};
      expect(oldIds, hasLength(3));

      final snapshot = await reminders.saveExtractedPrescription(verifiedDraft(id: 'rec-2'));
      expect(snapshot.activePrescription?.id, 'rec-2');
      expect(alarms.scheduled, isEmpty);
      expect(alarms.cancelCalls.last.toSet(), oldIds);
      final old = (storedPatient()['reminders'] as List).cast<Map<String, dynamic>>();
      expect(old.every((r) => r['active'] == false && (r['notificationIds'] as List).isEmpty), isTrue);
    });
  });

  group('creating reminders (confirmDraft)', () {
    test('needs the saved prescription to be verified, active and the same revision', () async {
      final reminders = service();
      await expectLater(
        reminders.confirmDraft(verifiedDraft()),
        throwsA(isA<ReminderException>().having((e) => e.code, 'code', 'VERIFIED_PRESCRIPTION_REQUIRED')),
      );
      await reminders.saveExtractedPrescription(verifiedDraft());
      await expectLater(reminders.confirmDraft(verifiedDraft(planRevision: 2)), throwsA(isA<ReminderException>()));
    });

    test('creates one reminder per medicine, starting today (India date)', () async {
      now = DateTime.utc(2026, 12, 9, 20); // 01:30 on 10 Dec in India
      final snapshot = await saveAndConfirm(service(), verifiedDraft());
      expect(snapshot.reminders.map((r) => r.id), ['rec-1:1:rec-1-0', 'rec-1:1:rec-1-1']);
      final metformin = snapshot.reminders.last;
      expect(metformin.times, ['09:00', '21:00']);
      expect(metformin.startDate, '2026-12-10');
      expect(metformin.endDate, isNull, reason: 'KNOWN ISSUE #10 (copied): reminders never end');
      expect(metformin.active, isTrue);
      expect(metformin.notificationIds, [
        reminderNotificationId('user-1:rec-1:1:rec-1-1:09:00'),
        reminderNotificationId('user-1:rec-1:1:rec-1-1:21:00'),
      ]);
    });

    test('a reminder is on only when enabled, confirmed and every time is set; empty times are removed', () async {
      final reminders = service();
      final draft = verifiedDraft(
        times: const [
          ['08:00'],
          ['09:00', ''],
        ],
      );
      final snapshot = await saveAndConfirm(reminders, draft);
      expect(snapshot.reminders.first.active, isTrue);
      expect(snapshot.reminders.last.active, isFalse);
      expect(snapshot.reminders.last.times, ['09:00']);

      final disabled = draft.copyWith(
        medicines: [draft.medicines.first.copyWith(enabled: false), draft.medicines.last],
      );
      final again = await reminders.confirmDraft(disabled);
      expect(again.reminders.first.active, isFalse);
    });

    test('schedules one daily alarm per dose time with the PWA texts', () async {
      await saveAndConfirm(service(), verifiedDraft());
      final scheduled = alarms.scheduleCalls.last;
      expect(scheduled, hasLength(3));
      final evening = scheduled.last;
      expect(evening.id, reminderNotificationId('user-1:rec-1:1:rec-1-1:21:00'));
      expect(evening.title, 'दवा लेने का समय');
      expect(evening.body, 'Metformin लेने का समय हो गया है।');
      expect((evening.patientId, evening.reminderId, evening.scheduledTime), (patient, 'rec-1:1:rec-1-1', '21:00'));
      expect((evening.dailyHour, evening.dailyMinute, evening.at), (21, 0, null));
    });

    test('asks for notification permission; when refused, nothing is scheduled', () async {
      alarms = FakeReminderNotifications(granted: false, grantOnRequest: false);
      final snapshot = await saveAndConfirm(service(), verifiedDraft());
      expect(alarms.permissionRequests, 1);
      expect(snapshot.notificationPermission, 'denied');
      expect(alarms.scheduled, isEmpty);
    });

    test('without phone notifications everything is saved and the permission is "unavailable"', () async {
      final snapshot = await saveAndConfirm(
        service(notifications: FakeReminderNotifications(supported: false)),
        verifiedDraft(),
      );
      expect(snapshot.notificationPermission, 'unavailable');
      expect(snapshot.reminders, hasLength(2));
    });

    test('confirming again replaces the same plan\'s reminders and their alarms', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final snapshot = await reminders.confirmDraft(
        verifiedDraft(
          times: const [
            ['07:00'],
            ['10:00', '22:00'],
          ],
        ),
      );
      expect(snapshot.reminders, hasLength(2));
      expect(alarms.scheduled.values.map((a) => a.scheduledTime).toSet(), {'07:00', '10:00', '22:00'});
    });
  });

  group('changing reminders', () {
    test('turning a reminder on needs a verified prescription', () async {
      final reminders = service();
      await expectLater(
        reminders.updateReminder(patient, 'missing', times: const ['08:00'], active: true),
        throwsA(isA<ReminderException>()),
      );
    });

    test('new times reschedule the alarms; empty times are dropped', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final snapshot = await reminders.updateReminder(
        patient,
        'rec-1:1:rec-1-0',
        times: const ['06:30', ''],
        active: true,
      );
      expect(snapshot.reminders.first.times, ['06:30']);
      expect(alarms.scheduled.values.map((a) => a.scheduledTime).toSet(), {'06:30', '09:00', '21:00'});
    });

    test('switching off cancels its alarms; deleting removes it', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      await reminders.updateReminder(patient, 'rec-1:1:rec-1-0', times: const ['08:00'], active: false);
      expect(alarms.scheduled.values.map((a) => a.scheduledTime).toSet(), {'09:00', '21:00'});

      final snapshot = await reminders.deleteReminder(patient, 'rec-1:1:rec-1-1');
      expect(snapshot.reminders.map((r) => r.id), ['rec-1:1:rec-1-0']);
      expect(alarms.scheduled, isEmpty);
    });
  });

  group('Taken / Not taken (recordAdherence, :959-998)', () {
    test('one outcome per dose; a new tap replaces it; nothing else changes', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      var snapshot = await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'TAKEN');
      expect(snapshot.todayTakenKeys, ['rec-1:1:rec-1-1:09:00']);
      expect(snapshot.progress.takenToday, 1);
      expect(snapshot.progress.scheduledToday, 3);

      snapshot = await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'NOT_TAKEN');
      expect(snapshot.todayTakenKeys, isEmpty);
      expect(snapshot.todayOutcomeByKey, {'rec-1:1:rec-1-1:09:00': 'NOT_TAKEN'});
      final events = storedPatient()['events'] as List;
      expect(events, hasLength(1));
      expect(events.single['occurrenceId'], 'user-1|rec-1|1|rec-1-1|2026-12-09|09:00');
      expect(events.single['scheduledAt'], '2026-12-09T09:00:00+05:30');

      final writes = storage.writes;
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'NOT_TAKEN');
      expect(storage.writes, writes, reason: 'the same outcome again changes nothing');
    });

    test('only for an active reminder and one of its times', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final rejected = throwsA(
        isA<ReminderException>().having((e) => e.code, 'code', 'ACTIVE_VERIFIED_REMINDER_REQUIRED'),
      );
      await expectLater(reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '10:00', 'TAKEN'), rejected);
      await reminders.updateReminder(patient, 'rec-1:1:rec-1-0', times: const ['08:00'], active: false);
      // KNOWN ISSUE #6 (copied): Taken on a switched-off reminder fails.
      await expectLater(reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN'), rejected);
    });

    test('two quick taps on different doses both stay recorded', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      await Future.wait([
        reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN'),
        reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'TAKEN'),
      ]);
      expect(storedPatient()['events'] as List, hasLength(2));
    });
  });

  group('Later (snooze, :1005-1023)', () {
    test('reminds once more in 15 minutes and records SNOOZED, not an outcome', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final snapshot = await reminders.snoozeFromApp(patient, 'rec-1:1:rec-1-1', '09:00');
      expect(snapshot.todayOutcomeByKey, isEmpty);
      final alarm = alarms.scheduleCalls.last.single;
      expect(alarm.id, reminderNotificationId('user-1:rec-1:1:rec-1-1:2026-12-09:snooze:0'));
      expect(alarm.body, 'Metformin लेने की याद दिला रहे हैं।');
      expect(alarm.at, now.add(const Duration(minutes: 15)));
      expect(alarm.dailyHour, isNull);
      final event = (storedPatient()['events'] as List).single as Map<String, dynamic>;
      expect(event['status'], 'SNOOZED');
      expect(event['medicineId'], 'rec-1:1:rec-1-1', reason: 'the PWA stores the reminder id here');
      expect(event.containsKey('occurrenceId'), isFalse);
    });

    test('KNOWN ISSUE #7 (copied): one snooze per medicine per day, even for another dose time', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      await reminders.snoozeFromApp(patient, 'rec-1:1:rec-1-1', '09:00');
      final calls = alarms.scheduleCalls.length;
      await reminders.snoozeFromApp(patient, 'rec-1:1:rec-1-1', '21:00');
      expect(alarms.scheduleCalls, hasLength(calls));
      expect(storedPatient()['events'] as List, hasLength(1));

      now = now.add(const Duration(days: 1));
      await reminders.snoozeFromApp(patient, 'rec-1:1:rec-1-1', '09:00');
      expect(alarms.scheduleCalls, hasLength(calls + 1), reason: 'a new day allows a new snooze');
    });
  });

  group('progress and streak (:618-657)', () {
    Future<MedicineReminderService> takeAll(MedicineReminderService reminders) async {
      for (final (id, time) in [
        ('rec-1:1:rec-1-0', '08:00'),
        ('rec-1:1:rec-1-1', '09:00'),
        ('rec-1:1:rec-1-1', '21:00'),
      ]) {
        await reminders.recordAdherenceFromApp(patient, id, time, 'TAKEN');
      }
      return reminders;
    }

    test('counts the days on which every dose was taken', () async {
      final reminders = service();
      now = DateTime.utc(2026, 12, 7, 3, 30);
      await saveAndConfirm(reminders, verifiedDraft());
      await takeAll(reminders);
      now = DateTime.utc(2026, 12, 8, 3, 30);
      await takeAll(reminders);
      now = DateTime.utc(2026, 12, 9, 3, 30);

      var snapshot = await reminders.snapshot(patient);
      expect(snapshot.progress.currentStreakDays, 2, reason: 'an unfinished today does not end the streak');
      expect(snapshot.progress.takenToday, 0);

      await takeAll(reminders);
      snapshot = await reminders.snapshot(patient);
      expect(snapshot.progress.currentStreakDays, 3);
      expect(snapshot.progress.takenToday, 3);
    });

    test('a dose recorded as not taken today ends the streak', () async {
      final reminders = service();
      now = DateTime.utc(2026, 12, 8, 3, 30);
      await saveAndConfirm(reminders, verifiedDraft());
      await takeAll(reminders);
      now = DateTime.utc(2026, 12, 9, 3, 30);
      final snapshot = await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'NOT_TAKEN');
      expect(snapshot.progress.currentStreakDays, 0);
    });

    test('a missed day ends the streak', () async {
      final reminders = service();
      now = DateTime.utc(2026, 12, 7, 3, 30);
      await saveAndConfirm(reminders, verifiedDraft());
      await takeAll(reminders);
      now = DateTime.utc(2026, 12, 9, 3, 30);
      expect((await reminders.snapshot(patient)).progress.currentStreakDays, 0);
    });

    test('NEW DESIGN: the week strip counts the last 7 days, oldest first, with the streak rules', () async {
      final reminders = service();
      now = DateTime.utc(2026, 12, 7, 3, 30);
      await saveAndConfirm(reminders, verifiedDraft());
      await takeAll(reminders);
      now = DateTime.utc(2026, 12, 8, 3, 30);
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN');
      now = DateTime.utc(2026, 12, 9, 3, 30);

      final week = (await reminders.snapshot(patient)).progress.week;
      expect(
        [for (final day in week) day.date],
        ['2026-12-03', '2026-12-04', '2026-12-05', '2026-12-06', '2026-12-07', '2026-12-08', '2026-12-09'],
      );
      expect(
        [for (final day in week) (day.scheduled, day.taken)],
        [(0, 0), (0, 0), (0, 0), (0, 0), (3, 3), (3, 1), (3, 0)],
        reason: 'nothing was due before the reminders started',
      );
    });

    test('NEW DESIGN: no week strip when no reminder is on', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      for (final id in ['rec-1:1:rec-1-0', 'rec-1:1:rec-1-1']) {
        final reminder = (await reminders.snapshot(patient)).reminders.firstWhere((r) => r.id == id);
        await reminders.updateReminder(patient, id, times: reminder.times, active: false);
      }
      expect((await reminders.snapshot(patient)).progress.week, isEmpty);
    });
  });

  group('alarms after login, restart and logout', () {
    test('a missing alarm schedules them all again; nothing missing does nothing', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      final calls = alarms.scheduleCalls.length;
      await reminders.reconcileNotifications(patient);
      expect(alarms.scheduleCalls, hasLength(calls));

      alarms.scheduled.remove(alarms.scheduled.keys.first);
      await reminders.reconcileNotifications(patient);
      expect(alarms.scheduleCalls, hasLength(calls + 1));
      expect(alarms.scheduled, hasLength(3));
    });

    test('a refused permission is saved as "denied"', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      alarms.granted = false;
      expect((await reminders.reconcileNotifications(patient)).notificationPermission, 'denied');
    });

    test('logout cancels only this patient\'s alarms', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      // An alarm of another patient on the same phone.
      alarms.scheduled[1] = const ReminderAlarm(
        id: 1,
        title: 't',
        body: 'b',
        patientId: 'someone-else',
        reminderId: 'r',
        scheduledTime: '08:00',
      );
      await reminders.suspendNotifications(patient);
      expect(alarms.scheduled.keys, [1]);
    });
  });

  group('reading old or damaged data (:401-538)', () {
    test('unreadable data counts as an empty store', () async {
      storage.value = '{not json';
      final snapshot = await service().snapshot(patient);
      expect(snapshot.reminders, isEmpty);
      expect(snapshot.activePrescription, isNull);
    });

    test(
      'an unverified prescription can never be active; its reminders are switched off and alarms cancelled',
      () async {
        storage.value = jsonEncode({
          'patients': {
            patient: {
              'prescriptions': [
                {
                  'id': 'old',
                  'processedAt': '2026-12-01T00:00:00.000Z',
                  'status': 'VERIFIED',
                  'medicines': [
                    {
                      'id': 'm',
                      'medicineName': 'A',
                      'dosageText': '',
                      'confirmed': true,
                      'requiresConfirmation': false,
                    },
                  ],
                },
              ],
              'activePrescriptionId': 'old',
              'reminders': [
                {
                  'id': 'r',
                  'prescriptionId': 'old',
                  'medicineName': 'A',
                  'times': ['08:00'],
                  'active': true,
                  'confirmed': true,
                  'notificationIds': [42],
                  'startDate': '2026-12-01',
                },
              ],
              'events': [
                {'id': 'e', 'reminderId': 'r', 'scheduledAt': '2026-12-01T08:00:00+05:30', 'status': 'TAKEN'},
              ],
            },
          },
        });
        await service().snapshot(patient);
        final saved = storedPatient();
        final prescription = (saved['prescriptions'] as List).single as Map<String, dynamic>;
        expect(prescription['verificationStatus'], 'UNVERIFIED');
        expect(prescription['status'], 'PENDING_VERIFICATION');
        expect(prescription['activePlan'], isFalse);
        expect(prescription['planRevision'], 1);
        expect((prescription['medicines'] as List).single['medicineIndex'], 0);
        expect(saved['activePrescriptionId'], isNull);
        final reminder = (saved['reminders'] as List).single as Map<String, dynamic>;
        expect(reminder['active'], isFalse);
        expect(reminder['medicineId'], 'm');
        expect(alarms.cancelCalls.single, [42]);
        final event = (saved['events'] as List).single as Map<String, dynamic>;
        expect(event['occurrenceId'], 'user-1|old|1|m|2026-12-01|08:00');
        expect(event['scheduledDate'], '2026-12-01');
        expect(event['scheduledTime'], '08:00');
      },
    );
  });

  group('taps on an alarm (initialize, :761-786)', () {
    Future<(MedicineReminderService, List<String>, String)> listening() async {
      final reminders = service();
      final snapshot = await saveAndConfirm(reminders, verifiedDraft());
      final refreshed = <String>[];
      await reminders.initialize(refreshed.add);
      final amlodipine = snapshot.reminders.firstWhere((r) => r.medicineName == 'Amlodipine').id;
      return (reminders, refreshed, amlodipine);
    }

    test('"ले ली" saves Taken for that dose, then refreshes that patient', () async {
      final (reminders, refreshed, amlodipine) = await listening();
      alarms.tap(reminderActionTaken, patientId: patient, reminderId: amlodipine, time: '08:00');
      await pumpEventQueue();
      expect((await reminders.snapshot(patient)).todayOutcomeByKey['$amlodipine:08:00'], 'TAKEN');
      expect(refreshed, [patient]);
    });

    test('"बाद में याद दिलाएँ" reminds once more in 15 minutes; the dose stays open', () async {
      final (reminders, refreshed, amlodipine) = await listening();
      alarms.tap(reminderActionSnooze, patientId: patient, reminderId: amlodipine, time: '08:00');
      await pumpEventQueue();
      final snooze = alarms.scheduleCalls.last.single;
      expect(snooze.at, now.add(const Duration(minutes: 15)));
      expect(snooze.body, 'Amlodipine लेने की याद दिला रहे हैं।');
      expect(snooze.scheduledTime, '08:00');
      expect((await reminders.snapshot(patient)).todayOutcomeByKey, isEmpty);
      expect(refreshed, [patient]);
    });

    test('a tap on the alarm itself only refreshes', () async {
      final (reminders, refreshed, amlodipine) = await listening();
      final writes = storage.writes;
      alarms.tap(null, patientId: patient, reminderId: amlodipine, time: '08:00');
      await pumpEventQueue();
      expect(storage.writes, writes);
      expect(refreshed, [patient]);
    });

    test('"ले ली" on a reminder that is off fails silently: nothing saved, no refresh', () async {
      final (reminders, refreshed, amlodipine) = await listening();
      await reminders.updateReminder(patient, amlodipine, times: ['08:00'], active: false);
      alarms.tap(reminderActionTaken, patientId: patient, reminderId: amlodipine, time: '08:00');
      await pumpEventQueue();
      expect((await reminders.snapshot(patient)).todayOutcomeByKey, isEmpty);
      expect(refreshed, isEmpty);
    });

    test('an alarm without its patient, reminder or time is ignored', () async {
      final (_, refreshed, amlodipine) = await listening();
      alarms.tap(reminderActionTaken, patientId: '', reminderId: amlodipine, time: '08:00');
      alarms.tap(reminderActionTaken, patientId: patient, reminderId: '', time: '08:00');
      alarms.tap(null, patientId: patient, reminderId: amlodipine, time: '');
      await pumpEventQueue();
      expect(refreshed, isEmpty);
    });

    test('where the phone cannot show alarms, nothing listens', () async {
      final web = FakeReminderNotifications(supported: false);
      final stop = await service(notifications: web).initialize((_) {});
      expect(web.listenCalls, 0);
      stop();
    });

    test('the returned function stops listening', () async {
      final stop = await service().initialize((_) {});
      expect(alarms.listeners, hasLength(1));
      stop();
      expect(alarms.listeners, isEmpty);
    });
  });

  group('adherence questions answered on the phone (answerAdherenceQuestion, :693-759)', () {
    const pendingHinglish = 'Aaj ki kaunsi medicine pending hai?';
    const hindiClosing = '। रिकॉर्ड न होना पक्की छूटी खुराक नहीं है; दवाइयाँ टैब में जाँचें।';

    test('today: upcoming, time passed with no record, not taken and skipped, in the PWA words', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      // 09:00 in India: 08:00 and 09:00 have passed, 21:00 is still to come.
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'en'),
        'आज का रिकॉर्ड: आगे के रिमाइंडर: Metformin — 21:00। '
        'समय बीत गया, लेने का रिकॉर्ड नहीं: Amlodipine — 08:00, Metformin — 09:00$hindiClosing',
        reason: '"kaunsi" makes it a Hindi answer even in the English app',
      );

      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN');
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'NOT_TAKEN');
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'en'),
        'आज का रिकॉर्ड: आगे के रिमाइंडर: Metformin — 21:00। “नहीं ली” दर्ज: Metformin — 09:00$hindiClosing',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Which medicine is pending today?', 'en'),
        'Today’s record: Upcoming reminders: Metformin — 21:00. Marked not taken: Metformin — 09:00. '
        'No record alone does not confirm a missed dose; check Medicines.',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Which medicine is pending today?', 'hi'),
        startsWith('आज का रिकॉर्ड: '),
      );

      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'SKIPPED');
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'hi'),
        'आज का रिकॉर्ड: आगे के रिमाइंडर: Metformin — 21:00। “छोड़ दी” दर्ज: Metformin — 09:00$hindiClosing',
      );
    });

    test('all taken, the streak, then yesterday from the next day', () async {
      now = DateTime.utc(2026, 12, 9, 16, 30); // 22:00 in India
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN');
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '09:00', 'TAKEN');
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-1', '21:00', 'TAKEN');
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'hi'),
        'उस दिन के सभी पुष्ट रिमाइंडर “ले ली” दर्ज हैं।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Meri medicine lene ki streak kitni hai?', 'en'),
        'आपकी दर्ज दवा लेने की लगातार अवधि 1 दिन है।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'What is my medicine streak?', 'en'),
        'Your recorded medicine adherence streak is 1 days.',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Kal ki missed medicines dikhao.', 'hi'),
        'उस दिन के लिए कोई पुष्ट दवा रिमाइंडर दर्ज नहीं है।',
        reason: 'the reminders start today, so yesterday has none',
      );

      now = DateTime.utc(2026, 12, 10, 4); // 09:30 the next day in India
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Kal ki missed medicines dikhao.', 'hi'),
        'उस दिन के सभी पुष्ट रिमाइंडर “ले ली” दर्ज हैं।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'hi'),
        'आज का रिकॉर्ड: आगे के रिमाइंडर: Metformin — 21:00। '
        'समय बीत गया, लेने का रिकॉर्ड नहीं: Amlodipine — 08:00, Metformin — 09:00$hindiClosing',
      );

      now = DateTime.utc(2026, 12, 11, 4); // two days later: yesterday had no records
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Show yesterday missed medicines', 'en'),
        'Yesterday’s record: Time passed, no taken record: Amlodipine — 08:00, Metformin — 09:00, '
        'Metformin — 21:00. No record alone does not confirm a missed dose; check Medicines.',
      );
    });

    test('"today" is the India day: just after midnight every dose is still to come', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      now = DateTime.utc(2026, 12, 9, 19); // 00:30 on 10 December in India
      expect(
        await reminders.answerAdherenceQuestion(patient, pendingHinglish, 'hi'),
        'आज का रिकॉर्ड: आगे के रिमाइंडर: Amlodipine — 08:00, Metformin — 09:00, Metformin — 21:00$hindiClosing',
      );
    });

    test('a dose marked by mistake: it says where to change it and changes nothing', () async {
      final reminders = service();
      await saveAndConfirm(reminders, verifiedDraft());
      await reminders.recordAdherenceFromApp(patient, 'rec-1:1:rec-1-0', '08:00', 'TAKEN');
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Maine galti se medicine taken mark kar di.', 'en'),
        'आज की उसी दवा और समय के लिए दवाइयाँ टैब में “नहीं ली” चुनें। मैंने अभी रिकॉर्ड नहीं बदला है।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Kal galti se medicine taken mark kar di.', 'en'),
        'कल का रिकॉर्ड दवाइयाँ टैब से अभी नहीं बदल सकता। मैंने रिकॉर्ड नहीं बदला है।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'By mistake I marked it taken', 'en'),
        'For today’s dose, select “Not taken” in Medicines for the same medicine and time. '
        'I have not changed the record.',
      );
      expect((await reminders.snapshot(patient)).todayOutcomeByKey, {'rec-1:1:rec-1-0:08:00': 'TAKEN'});
    });

    test('no reminders, another patient, and questions it leaves to Sehat Saathi', () async {
      final reminders = service();
      expect(
        await reminders.answerAdherenceQuestion(patient, 'Meri medicine lene ki streak kitni hai?', 'hi'),
        'अभी कोई पुष्ट दवा रिमाइंडर नहीं है, इसलिए लेने की लगातार अवधि उपलब्ध नहीं है।',
      );
      expect(
        await reminders.answerAdherenceQuestion(patient, 'What is my medicine streak?', 'en'),
        'No confirmed medicine reminders are active, so an adherence streak is unavailable.',
      );
      await saveAndConfirm(reminders, verifiedDraft());
      expect(
        await reminders.answerAdherenceQuestion('user-2', pendingHinglish, 'hi'),
        'उस दिन के लिए कोई पुष्ट दवा रिमाइंडर दर्ज नहीं है।',
      );
      expect(
        await reminders.answerAdherenceQuestion('user-2', 'Which medicine is pending today?', 'en'),
        'No confirmed medicine reminders are recorded for that day.',
      );
      expect(await reminders.answerAdherenceQuestion(patient, 'Mujhe Metformin kab leni hai?', 'hi'), isNull);
      expect(await reminders.answerAdherenceQuestion(patient, 'Should I take a missed dose now?', 'en'), isNull);
    });
  });
}
