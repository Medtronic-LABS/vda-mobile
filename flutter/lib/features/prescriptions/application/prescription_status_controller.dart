import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_chat_texts.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_status_store.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

final prescriptionStatusStoreProvider = Provider<PrescriptionStatusStore>((ref) => PrescriptionStatusStore());

final prescriptionStatusControllerProvider = NotifierProvider<PrescriptionStatusController, PrescriptionStatusState>(
  PrescriptionStatusController.new,
);

class PrescriptionStatusState {
  const PrescriptionStatusState({this.notice, this.latestSubmission});

  /// The green banner's text (App.tsx:1359-1367). Null hides the banner.
  final String? notice;

  /// The newest submission from the last status check (PWA `latestPrescriptionSubmission`, App.tsx:546).
  /// The Medicines tab shows it while the health worker has not decided.
  final PrescriptionSubmission? latestSubmission;

  PrescriptionStatusState copyWith({
    String? Function()? notice,
    PrescriptionSubmission? Function()? latestSubmission,
  }) => PrescriptionStatusState(
    notice: notice != null ? notice() : this.notice,
    latestSubmission: latestSubmission != null ? latestSubmission() : this.latestSubmission,
  );
}

/// The prescription status check, copied from the PWA's `refreshVerifiedPrescription` (App.tsx:493-592).
///
/// Each check reads `GET /sessions/{id}/prescriptions/current`. When the newest submission has a new health-worker
/// decision (VERIFIED, REJECTED or NEEDS_RESUBMISSION), the patient is told once: a green banner and a chat message
/// with the same text. One instance per signed-in patient: a new patient resets everything.
///
/// Who calls it: the app shell (once per session, every 60 s while visible, when the app comes back), an upload
/// (one check right after), and a session recovery (App.tsx:675, 722-748, 1011).
class PrescriptionStatusController extends Notifier<PrescriptionStatusState> {
  /// Changes whenever the patient changes, so a check that ends late for an old patient is dropped.
  int _generation = 0;

  /// The check running now, shared by callers asking for the same patient and session (App.tsx:501-582).
  ({String key, Future<CurrentPrescriptionState?> future})? _inFlight;

  @override
  PrescriptionStatusState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    _inFlight = null;
    // A check that ends after the app or the patient is gone must not touch this controller.
    ref.onDispose(() => _generation++);
    return const PrescriptionStatusState();
  }

  PrescriptionStatusStore get _store => ref.read(prescriptionStatusStoreProvider);

  /// Checks the status for [sessionId], or the chat's current session. Returns the status reply, or null when
  /// there is no patient or session, or the patient changed meanwhile. Throws when the request fails.
  Future<CurrentPrescriptionState?> refresh({String? sessionId}) async {
    final userId = ref.read(authControllerProvider).user?.id;
    final targetSessionId = sessionId ?? ref.read(chatControllerProvider).sessionId;
    if (userId == null || targetSessionId == null) return null;
    final generation = _generation;
    final key = '$userId:$targetSessionId';

    final running = _inFlight;
    final Future<CurrentPrescriptionState?> future;
    if (running != null && running.key == key) {
      future = running.future;
    } else {
      future = _check(userId, targetSessionId, generation);
      _inFlight = (key: key, future: future);
      void clear() {
        if (identical(_inFlight?.future, future)) _inFlight = null;
      }

      unawaited(future.then<void>((_) => clear(), onError: (Object _) => clear()));
    }
    final result = await future;
    return generation == _generation ? result : null;
  }

  Future<CurrentPrescriptionState?> _check(String userId, String sessionId, int generation) async {
    final current = await ref.read(prescriptionApiProvider).current(sessionId);
    if (generation != _generation) return null;
    final submission = current.latestSubmission;
    if (submission != null) {
      final cursor = '${submission.id}:${submission.verificationStatus}:${submission.updatedAt ?? ''}';
      final savedCursor = await _store.readCursor(userId);
      if (generation != _generation) return null;
      if (savedCursor != cursor) {
        // KNOWN ISSUE #47 (copied): the text is fixed in the language of this moment, and a pending new upload
        // does not clear an older decision's banner (only a new decision or Dismiss changes it).
        final notice = prescriptionDecisionNotice(submission.verificationStatus, ref.read(languageProvider));
        if (notice != null) {
          await _store.saveNotice(userId, notice);
          if (generation == _generation) {
            state = state.copyWith(notice: () => notice);
            // Clinical review: Sehat Saathi itself tells the patient once the CHO has decided (App.tsx:528-537).
            ref.read(chatControllerProvider.notifier).addPrescriptionStatusMessage(cursor, notice);
          }
        }
        await _store.saveCursor(userId, cursor);
      } else {
        // Already announced: show the saved notice again, unless the patient dismissed it (App.tsx:541-544).
        final savedNotice = await _store.readNotice(userId);
        if (generation == _generation) state = state.copyWith(notice: () => savedNotice);
      }
    }
    if (generation != _generation) return null;
    state = state.copyWith(latestSubmission: () => current.latestSubmission);
    // Save a verified active plan on the phone, send it to /prescription-context, and keep the Medicines tab's
    // prescription up to date (App.tsx:547-575). A failure here fails the whole check, as in the PWA.
    await ref.read(medicineRemindersControllerProvider.notifier).applyPrescriptionState(userId, sessionId, current);
    if (generation != _generation) return null;
    return current;
  }

  /// The banner's "ठीक है / Dismiss": hides it and deletes the saved notice (App.tsx:1362-1365).
  /// The saved status stays, so the same decision is not announced again.
  void dismiss() {
    state = state.copyWith(notice: () => null);
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId != null) unawaited(_store.removeNotice(userId).then<void>((_) {}, onError: (Object _) {}));
  }
}
