import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminder_service.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_store_storage.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_rules.dart';
import 'package:uuid/uuid.dart';

/// The phone's notification system. `main.dart` puts the real alarms in on Android (`PhoneReminderNotifications`);
/// elsewhere, and in tests, reminders are saved but nothing rings, like the PWA's web build.
final reminderNotificationsProvider = Provider<ReminderNotifications>(
  (ref) => const UnsupportedReminderNotifications(),
);

final reminderStoreStorageProvider = Provider<ReminderStoreStorage>((ref) => const ReminderStoreStorage());

final medicineReminderServiceProvider = Provider<MedicineReminderService>(
  (ref) => MedicineReminderService(
    storage: ref.watch(reminderStoreStorageProvider),
    notifications: ref.watch(reminderNotificationsProvider),
  ),
);

final medicineRemindersControllerProvider = NotifierProvider<MedicineRemindersController, MedicineRemindersState>(
  MedicineRemindersController.new,
);

/// The amber note when the reminder times could not reach the chat backend (App.tsx:489). Hindi only, as in the PWA.
const contextSyncErrorText = 'दवा रिमाइंडर इस फोन में सेव हैं, लेकिन VDA चैट से अभी सिंक नहीं हो पाए।';

final _clockTime = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');

class MedicineRemindersState {
  const MedicineRemindersState({this.snapshot = MedicineReminderSnapshot.empty, this.draft, this.contextSyncError});

  final MedicineReminderSnapshot snapshot;

  /// The prescription the Medicines tab and the reminders screen show when no reminders are set yet
  /// (PWA `prescriptionReminderDraft`).
  final PrescriptionReminderDraft? draft;
  final String? contextSyncError;

  MedicineRemindersState copyWith({
    MedicineReminderSnapshot? snapshot,
    PrescriptionReminderDraft? Function()? draft,
    String? Function()? contextSyncError,
  }) => MedicineRemindersState(
    snapshot: snapshot ?? this.snapshot,
    draft: draft != null ? draft() : this.draft,
    contextSyncError: contextSyncError != null ? contextSyncError() : this.contextSyncError,
  );
}

/// The patient's reminders as the app shows them, plus the work App.tsx does around the reminder engine: saving
/// the verified plan from each status check, and telling the chat backend about it (App.tsx:445-575, 1232-1274).
class MedicineRemindersController extends Notifier<MedicineRemindersState> {
  int _generation = 0;
  String? _userId;

  /// The verified plan already saved, so the same plan is not saved again on every check (App.tsx:551-557).
  String? _resolvedPlanKey;

  /// What was last sent to `/prescription-context`, or last failed, so it is not sent again (App.tsx:466-472).
  String? _syncedKey;
  String? _failedKey;
  PrescriptionReminderDraft? _activeVerifiedDraft;

  MedicineReminderService get _service => ref.read(medicineReminderServiceProvider);

  /// A draft of the verified plan from the last status check (App.tsx:549), used when the patient opens the
  /// reminder set-up from a status check.
  PrescriptionReminderDraft? get activeVerifiedDraft => _activeVerifiedDraft;

  @override
  MedicineRemindersState build() {
    final userId = ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    // A new account starts clean (App.tsx:153-175).
    _generation++;
    _userId = userId;
    _resolvedPlanKey = null;
    _syncedKey = null;
    _failedKey = null;
    _activeVerifiedDraft = null;
    ref.onDispose(() {
      _generation++;
      _stopAlarmTaps?.call();
      _stopAlarmTaps = null;
    });
    if (userId != null) {
      final generation = _generation;
      // The saved reminders show as soon as the patient is signed in (App.tsx:260, 267).
      unawaited(
        _service.snapshot(userId).then<void>((snapshot) {
          if (generation == _generation) state = state.copyWith(snapshot: snapshot);
        }, onError: (Object _) {}),
      );
      unawaited(_startAlarms(userId, generation));
    }
    return const MedicineRemindersState();
  }

  String _newDraftId() => const Uuid().v4();

  /// Stops listening for taps on this patient's alarms.
  void Function()? _stopAlarmTaps;

  /// After sign-in and on app start (App.tsx:279-296): listen for taps on the alarms, then schedule all alarms
  /// again if any is missing (after a reboot, a reinstall or a sign-out). A tap refreshes the screen when the alarm
  /// is this patient's. If the phone's notifications cannot be set up, the permission shows as `unknown`.
  Future<void> _startAlarms(String userId, int generation) async {
    try {
      final stop = await _service.initialize((patientId) {
        if (generation != _generation || patientId != userId) return;
        unawaited(
          _service.snapshot(patientId).then<void>((snapshot) {
            if (generation == _generation) state = state.copyWith(snapshot: snapshot);
          }, onError: (Object _) {}),
        );
      });
      if (generation != _generation) {
        stop();
        return;
      }
      _stopAlarmTaps = stop;
      final snapshot = await _service.reconcileNotifications(userId);
      if (generation == _generation) state = state.copyWith(snapshot: snapshot);
    } catch (_) {
      if (generation == _generation) {
        state = state.copyWith(snapshot: state.snapshot.withNotificationPermission('unknown'));
      }
    }
  }

  /// The reminder part of each prescription status check (App.tsx:547-575). A verified active plan is saved on the
  /// phone (once per plan version) and sent to the chat backend; the newest prescription becomes the draft the
  /// Medicines tab shows.
  Future<void> applyPrescriptionState(String userId, String sessionId, CurrentPrescriptionState current) async {
    if (userId != _userId) return;
    final generation = _generation;
    final activeVerified = current.activePlan;
    if (activeVerified != null) {
      final draft = draftFromRecord(userId, activeVerified, _newDraftId(), DateTime.now());
      _activeVerifiedDraft = draft;
      final planKey = '${activeVerified.id}:${activeVerified.planRevision}:${activeVerified.updatedAt ?? ''}';
      final MedicineReminderSnapshot snapshot;
      if (_resolvedPlanKey != planKey) {
        snapshot = await _service.saveExtractedPrescription(draft);
        if (generation == _generation) _resolvedPlanKey = planKey;
      } else {
        snapshot = await _service.snapshot(userId);
      }
      if (generation != _generation) return;
      state = state.copyWith(snapshot: snapshot);
      await syncContext(sessionId, snapshot);
    } else {
      _activeVerifiedDraft = null;
    }
    if (generation != _generation) return;
    final latest = current.latestSubmission;
    final now = DateTime.now();
    final PrescriptionReminderDraft? display;
    if (latest?.id == activeVerified?.id) {
      display = activeVerified == null ? null : draftFromRecord(userId, activeVerified, _newDraftId(), now);
    } else if (latest != null) {
      display = draftFromSubmission(userId, latest, _newDraftId(), now);
    } else {
      display = draftFromRecord(userId, activeVerified!, _newDraftId(), now);
    }
    state = state.copyWith(draft: () => display);
  }

  /// Sends the verified plan and the confirmed reminder times to the chat backend (App.tsx:445-491). Only reminders
  /// that are on, confirmed and have valid times go. The same content is not sent twice, and after a failure it is
  /// not retried until something changes; the failure shows once as an amber note. Reminders still work on the
  /// phone either way.
  Future<void> syncContext(String sessionId, MedicineReminderSnapshot snapshot) async {
    final generation = _generation;
    final prescription = snapshot.activePrescription;
    if (prescription == null || prescription.id.isEmpty || prescription.verificationStatus != 'VERIFIED') return;
    final reminders = [
      for (final reminder in snapshot.reminders)
        if (reminder.active &&
            reminder.confirmed &&
            reminder.prescriptionId == prescription.id &&
            reminder.times.isNotEmpty &&
            reminder.times.every(_clockTime.hasMatch))
          (medicineName: reminder.medicineName, times: reminder.times),
    ];
    final key = jsonEncode({
      'sessionId': sessionId,
      'prescriptionId': prescription.id,
      'planRevision': prescription.planRevision,
      'reminders': [
        for (final reminder in reminders) {'medicineName': reminder.medicineName, 'times': reminder.times},
      ],
    });
    if (key == _syncedKey || key == _failedKey) return;
    try {
      await ref
          .read(prescriptionApiProvider)
          .refreshContext(sessionId, prescription.id, prescription.planRevision, reminders);
      if (generation != _generation) return;
      _syncedKey = key;
      _failedKey = null;
      state = state.copyWith(contextSyncError: () => null);
    } catch (_) {
      if (generation != _generation) return;
      _failedKey = key;
      state = state.copyWith(contextSyncError: () => contextSyncErrorText);
    }
  }

  /// A replacement chat session must hear about the plan again (App.tsx:655-656).
  void resetContextSync() {
    _syncedKey = null;
    _failedKey = null;
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Prescription upload (App.tsx:996-1080)
  // ---------------------------------------------------------------------------------------------------------------

  /// Before the upload: a PROCESSING record (App.tsx:998-1001). Errors reach the caller, which then shows the upload
  /// error, as in the PWA.
  Future<void> beginUpload(String userId) async {
    final generation = _generation;
    await _service.beginPrescriptionProcessing(userId);
    final snapshot = await _service.snapshot(userId);
    if (generation == _generation) state = state.copyWith(snapshot: snapshot);
  }

  /// The upload failed: the PROCESSING record becomes EXTRACTION_FAILED (App.tsx:1017-1020).
  Future<void> uploadFailed(String userId) async {
    final generation = _generation;
    await _service.markPrescriptionExtractionFailed(userId);
    final snapshot = await _service.snapshot(userId);
    if (generation == _generation) state = state.copyWith(snapshot: snapshot);
  }

  /// The draft from the upload reply (App.tsx:1005-1007).
  PrescriptionReminderDraft draftForUpload(String userId, PrescriptionRecord upload) {
    final draft = draftFromRecord(userId, upload, _newDraftId(), DateTime.now());
    if (userId == _userId) state = state.copyWith(draft: () => draft);
    return draft;
  }

  /// Saves the uploaded prescription on the phone (App.tsx:1041-1043). Errors reach the caller.
  Future<MedicineReminderSnapshot> saveUpload(PrescriptionReminderDraft draft) async {
    final generation = _generation;
    final snapshot = await _service.saveExtractedPrescription(draft);
    if (generation == _generation) state = state.copyWith(snapshot: snapshot, draft: () => draft);
    return snapshot;
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Medicines tab and reminder screen actions (App.tsx:1232-1274)
  // ---------------------------------------------------------------------------------------------------------------

  String? get _sessionId => ref.read(chatControllerProvider).sessionId;

  /// What the Medicines tab's "रिमाइंडर समय चुनें" and "पर्ची अपलोड करें" buttons do
  /// (`openMedicineReminderConfiguration`, App.tsx:764-788). Returns true when the reminder screen should open;
  /// [MedicineRemindersState.draft] then holds a draft to review, or null to manage the saved reminders.
  ///
  /// KNOWN ISSUE #50 (copied): "पर्ची अपलोड करें" also comes here, so it checks the prescription status and opens
  /// the reminder screen; it never opens an upload.
  Future<bool> openReminderConfiguration() async {
    final userId = _userId;
    final active = state.snapshot.activePrescription;
    if (active != null && active.verificationStatus == 'VERIFIED' && active.activePlan && userId != null) {
      final configured = state.snapshot.reminders.any(
        (reminder) => reminder.prescriptionId == active.id && reminder.planRevision == active.planRevision,
      );
      state = state.copyWith(draft: () => configured ? null : localPrescriptionToReminderDraft(userId, active));
      return true;
    }
    if (state.draft != null) return true;
    // Nothing saved on the phone yet: check the server first (`refreshVerifiedPrescription(true)`, App.tsx:580-586).
    // As in the PWA, nothing opens when there is no session or the check fails.
    final generation = _generation;
    try {
      final current = await ref.read(prescriptionStatusControllerProvider.notifier).refresh();
      if (current == null || generation != _generation) return false;
    } catch (_) {
      return false;
    }
    final verified = _activeVerifiedDraft;
    if (verified != null) state = state.copyWith(draft: () => verified);
    return true;
  }

  Future<void> _apply(Future<MedicineReminderSnapshot> Function(String userId) action, {bool sync = false}) async {
    final userId = _userId;
    if (userId == null) return;
    final generation = _generation;
    final snapshot = await action(userId);
    if (generation != _generation) return;
    state = state.copyWith(snapshot: snapshot);
    final sessionId = _sessionId;
    if (sync && sessionId != null) await syncContext(sessionId, snapshot);
  }

  Future<void> refresh() => _apply(_service.snapshot, sync: true);

  /// Reads [userId]'s reminders again and shows them, with no server call: what the chat does before each question
  /// (`setMedicineReminderSnapshot(localSnapshot)`, App.tsx:1100-1102). Errors reach the caller.
  Future<MedicineReminderSnapshot> reload(String userId) async {
    final generation = _generation;
    final snapshot = await _service.snapshot(userId);
    if (generation == _generation && userId == _userId) state = state.copyWith(snapshot: snapshot);
    return snapshot;
  }

  /// Creates the reminders of a reviewed draft (App.tsx:1237-1242).
  Future<void> confirmDraft(PrescriptionReminderDraft draft) async {
    await _apply((_) => _service.confirmDraft(draft), sync: true);
    state = state.copyWith(draft: () => null);
  }

  Future<void> updateReminder(String reminderId, {required List<String> times, required bool active}) =>
      _apply((userId) => _service.updateReminder(userId, reminderId, times: times, active: active), sync: true);

  Future<void> deleteReminder(String reminderId) =>
      _apply((userId) => _service.deleteReminder(userId, reminderId), sync: true);

  Future<void> enableNotifications() => _apply(_service.enableNotifications);

  /// KNOWN ISSUE #6 (copied): only switches every reminder off; nothing is deleted (App.tsx:1261-1266).
  Future<void> disableAll() async {
    final userId = _userId;
    if (userId == null) return;
    for (final reminder in state.snapshot.reminders) {
      await _service.updateReminder(userId, reminder.id, times: reminder.times, active: false);
    }
    await refresh();
  }

  Future<void> recordAdherence(String reminderId, String time, AdherenceAction action) =>
      _apply((userId) => _service.recordAdherenceFromApp(userId, reminderId, time, action));

  Future<void> snooze(String reminderId, String time) =>
      _apply((userId) => _service.snoozeFromApp(userId, reminderId, time));
}
