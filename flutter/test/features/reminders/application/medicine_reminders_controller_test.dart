import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

import '../../../helpers/test_fakes.dart';

// The work App.tsx does around the reminder engine: saving the verified plan from each status check and telling the
// chat backend about it (App.tsx:445-575, 1232-1274).
void main() {
  late FakePrescriptionApi prescriptions;
  late MemoryReminderStoreStorage storage;
  late FakeReminderNotifications alarms;
  final user = UserProfile.fromJson(userJson());

  Future<ProviderContainer> ready() async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(FakeAuthService()),
        chatApiProvider.overrideWithValue(FakeChatApi()),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        chimePlayerProvider.overrideWithValue(RecordingChimePlayer()),
        prescriptionApiProvider.overrideWithValue(prescriptions),
        prescriptionStatusStoreProvider.overrideWithValue(MemoryPrescriptionStatusStore()),
        reminderStoreStorageProvider.overrideWithValue(storage),
        reminderNotificationsProvider.overrideWithValue(alarms),
        languageProvider.overrideWith(() => FixedLanguageController('hi')),
      ],
    );
    addTearDown(container.dispose);
    container
      ..read(chatControllerProvider)
      ..read(medicineRemindersControllerProvider);
    await settle();
    return container;
  }

  MedicineRemindersState reminders(ProviderContainer c) => c.read(medicineRemindersControllerProvider);
  MedicineRemindersController controller(ProviderContainer c) => c.read(medicineRemindersControllerProvider.notifier);
  Future<void> check(ProviderContainer c) => c.read(prescriptionStatusControllerProvider.notifier).refresh();

  setUp(() {
    prescriptions = FakePrescriptionApi();
    storage = MemoryReminderStoreStorage();
    alarms = FakeReminderNotifications();
  });

  group('each status check (App.tsx:547-575)', () {
    test('saves a verified active plan on the phone and shows it', () async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(activePlan: verifiedPlan());
      final c = await ready();
      await check(c);
      final snapshot = reminders(c).snapshot;
      expect(snapshot.activePrescription?.id, 'rec-1');
      expect(snapshot.activePrescription?.medicines.map((m) => m.medicineName), ['Amlodipine', 'Metformin']);
      expect(reminders(c).draft?.prescriptionId, 'rec-1');
      expect(reminders(c).draft?.medicines, hasLength(2));
      expect(controller(c).activeVerifiedDraft?.prescriptionId, 'rec-1');
    });

    test('saves the same plan version only once', () async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(activePlan: verifiedPlan());
      final c = await ready();
      await check(c);
      final writes = storage.writes;
      await check(c);
      expect(storage.writes, writes);

      prescriptions.onCurrent = () =>
          CurrentPrescriptionState(activePlan: verifiedPlan(updatedAt: '2026-12-10T10:00:00Z'));
      await check(c);
      expect(storage.writes, greaterThan(writes), reason: 'a changed plan is saved again');
    });

    test('the newest upload is the draft when it is not the active plan', () async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(
        activePlan: verifiedPlan(),
        latestSubmission: const PrescriptionSubmission(
          id: 'rec-2',
          extractionStatus: 'EXTRACTED',
          verificationStatus: 'PENDING_VERIFICATION',
        ),
      );
      final c = await ready();
      await check(c);
      expect(reminders(c).draft?.prescriptionId, 'rec-2');
      expect(reminders(c).draft?.medicines, isEmpty);
      expect(reminders(c).snapshot.activePrescription?.id, 'rec-1', reason: 'the verified plan still counts');
    });

    test('no plan and no upload: no draft', () async {
      final c = await ready();
      await check(c);
      expect(reminders(c).draft, isNull);
      expect(controller(c).activeVerifiedDraft, isNull);
      expect(prescriptions.contextCalls, isEmpty);
    });
  });

  group('telling the chat backend (/prescription-context, App.tsx:445-491)', () {
    Future<ProviderContainer> withReminders() async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(activePlan: verifiedPlan());
      final c = await ready();
      await check(c);
      final draft = reminders(c).draft!;
      await controller(c).confirmDraft(
        draft.copyWith(
          medicines: [
            draft.medicines.first.copyWith(times: ['08:00']),
            draft.medicines.last.copyWith(times: ['09:00', '']),
          ],
        ),
      );
      return c;
    }

    test('sends the verified plan, then only reminders that are on, confirmed and fully timed', () async {
      final c = await withReminders();
      expect(prescriptions.contextCalls.first.reminders, isEmpty, reason: 'the plan is sent before any reminder');
      final last = prescriptions.contextCalls.last;
      expect((last.sessionId, last.recordId, last.planRevision), ('session-1', 'rec-1', 1));
      expect(last.reminders.map((r) => r.medicineName), ['Amlodipine']);
      expect(last.reminders.single.times, ['08:00']);
      expect(reminders(c).draft, isNull, reason: 'the draft is done once reminders are created');
    });

    test('the same content is not sent twice', () async {
      final c = await withReminders();
      final calls = prescriptions.contextCalls.length;
      await controller(c).refresh();
      await check(c);
      expect(prescriptions.contextCalls, hasLength(calls));
    });

    test('a failure shows the amber note once and is not retried until something changes', () async {
      prescriptions.contextError = AppException('down');
      final c = await withReminders();
      expect(reminders(c).contextSyncError, 'दवा रिमाइंडर इस फोन में सेव हैं, लेकिन VDA चैट से अभी सिंक नहीं हो पाए।');
      final calls = prescriptions.contextCalls.length;
      await controller(c).refresh();
      expect(prescriptions.contextCalls, hasLength(calls));

      prescriptions.contextError = null;
      await controller(c).updateReminder('rec-1:1:rec-1-0', times: const ['07:00'], active: true);
      expect(prescriptions.contextCalls, hasLength(calls + 1));
      expect(reminders(c).contextSyncError, isNull);
    });

    test('a new chat session hears about the plan again', () async {
      final c = await withReminders();
      final calls = prescriptions.contextCalls.length;
      controller(c).resetContextSync();
      await controller(c).refresh();
      expect(prescriptions.contextCalls, hasLength(calls + 1));
    });
  });

  group('Medicines actions (App.tsx:1232-1274)', () {
    Future<ProviderContainer> confirmed() async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(activePlan: verifiedPlan());
      final c = await ready();
      await check(c);
      final draft = reminders(c).draft!;
      await controller(c).confirmDraft(
        draft.copyWith(
          medicines: [
            draft.medicines.first.copyWith(times: ['08:00']),
            draft.medicines.last.copyWith(times: ['09:00', '21:00']),
          ],
        ),
      );
      return c;
    }

    test('Taken, Not taken and Later update what the screens show', () async {
      final c = await confirmed();
      await controller(c).recordAdherence('rec-1:1:rec-1-0', '08:00', 'TAKEN');
      expect(reminders(c).snapshot.todayTakenKeys, ['rec-1:1:rec-1-0:08:00']);
      await controller(c).recordAdherence('rec-1:1:rec-1-0', '08:00', 'NOT_TAKEN');
      expect(reminders(c).snapshot.todayOutcomeByKey, {'rec-1:1:rec-1-0:08:00': 'NOT_TAKEN'});
      await controller(c).snooze('rec-1:1:rec-1-1', '09:00');
      expect(alarms.scheduleCalls.last.single.at, isNotNull);
    });

    test('KNOWN ISSUE #6 (copied): "clear all" only switches every reminder off', () async {
      final c = await confirmed();
      await controller(c).disableAll();
      final remaining = reminders(c).snapshot.reminders;
      expect(remaining, hasLength(2));
      expect(remaining.every((r) => !r.active), isTrue);
      expect(alarms.scheduled, isEmpty);
    });

    test('notification permission can be asked again', () async {
      alarms
        ..granted = false
        ..grantOnRequest = false;
      final c = await confirmed();
      expect(reminders(c).snapshot.notificationPermission, 'denied');
      alarms.grantOnRequest = true;
      await controller(c).enableNotifications();
      expect(reminders(c).snapshot.notificationPermission, 'granted');
      expect(alarms.scheduled, hasLength(3));
    });
  });

  test('a new account starts with an empty snapshot', () async {
    final c = await ready();
    expect(reminders(c).snapshot.reminders, isEmpty);
    expect(reminders(c).snapshot.activePrescription, isNull);
    expect(reminders(c).snapshot.notificationPermission, 'unknown');
  });
}
