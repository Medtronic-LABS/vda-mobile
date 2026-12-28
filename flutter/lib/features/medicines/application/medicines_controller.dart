// Prefixed: flutter_riverpod has its own AsyncError, which a parallel wait never throws.
import 'dart:async' as dart_async show AsyncError;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:uuid/uuid.dart';

final medicinesApiProvider = Provider<MedicinesApi>((ref) => MedicinesApi(ref.watch(apiClientProvider)));

/// A new id for each answer, so the server counts a double tap or a retry once.
final answerIdProvider = Provider<String Function()>(
  (ref) =>
      () => const Uuid().v4(),
);

class MedicinesState {
  const MedicinesState({
    this.plan,
    this.today,
    this.loading = false,
    this.failure,
    this.busySlot,
    this.busyVisit,
    this.answerFailure,
    this.failedSlot,
    this.failedVisit,
  });

  /// The plan and today's view from the last successful load (kept when a later load fails).
  final MedicinePlan? plan;
  final MedicinesToday? today;

  final bool loading;

  /// Why the last load failed; null after a successful one.
  final MedicinesFailure? failure;

  /// The time of day whose answer is being sent.
  final DoseSlot? busySlot;

  /// The visit whose answer is being sent.
  final int? busyVisit;

  /// Why the last answer failed, for the card it came from ([failedSlot] or [failedVisit]).
  final MedicinesFailure? answerFailure;
  final DoseSlot? failedSlot;
  final int? failedVisit;

  bool get loaded => plan != null && today != null;
}

final medicinesControllerProvider = NotifierProvider<MedicinesController, MedicinesState>(MedicinesController.new);

/// The patient's plan and today's medicines from the server, and the patient's answers. Nothing is kept on the
/// phone: every app start, return to the app and Medicines tab visit loads them again. A new account starts empty.
class MedicinesController extends Notifier<MedicinesState> {
  int _generation = 0;

  /// The build and the account a call began in. A call whose build or account has changed drops its result: the
  /// account is read directly, as this controller notices a new account only when it is next rebuilt.
  (int, String?) get _owner => (_generation, ref.read(authControllerProvider).user?.id);

  /// Still the same build and account, and not disposed (signed out, say) since the call began.
  bool _isCurrent((int, String?) owner) => ref.mounted && owner == _owner;

  /// The load in progress, shared by every caller that asks while it runs.
  Future<void>? _running;

  @override
  MedicinesState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    _running = null;
    return const MedicinesState();
  }

  MedicinesApi get _api => ref.read(medicinesApiProvider);

  bool get _signedIn => ref.read(authControllerProvider).user != null;

  /// Loads the plan and today's view together. A caller that asks while a load runs waits for that same load; a
  /// failed load keeps what was shown.
  Future<void> load() {
    if (!ref.mounted || !_signedIn) return Future.value();
    return _running ??= _load(_owner);
  }

  Future<void> _load((int, String?) owner) async {
    state = _copy(loading: true);
    try {
      final (plan, today) = await (_api.plan(), _api.today()).wait;
      if (!_isCurrent(owner)) return;
      state = _copy(plan: plan, today: today, loading: false, failure: () => null);
    } on ParallelWaitError<(MedicinePlan?, MedicinesToday?), (dart_async.AsyncError?, dart_async.AsyncError?)> catch (
      error
    ) {
      if (!_isCurrent(owner)) return;
      final cause = error.errors.$1?.error ?? error.errors.$2?.error;
      state = _copy(loading: false, failure: () => _failureOf(cause));
    } finally {
      if (_isCurrent(owner)) _running = null;
    }
  }

  /// Loads again after a change (an answer saved here, or a newer prescription approved). A load that began before
  /// the change may carry the old data, so it is waited for and a new one runs.
  Future<void> reload() async {
    if (_running case final running?) await running;
    await load();
  }

  /// One answer for every medicine of [slot] today ("Taken", "Later", "Not taken").
  Future<void> answer(DoseSlot slot, DoseResponse response) async {
    final today = state.today;
    if (today == null || state.busySlot != null || state.busyVisit != null) return;
    final owner = _owner;
    state = _copy(busySlot: () => slot, answerFailure: () => null, failedSlot: () => null, failedVisit: () => null);
    try {
      await _api.answerSlot(
        day: today.day,
        slot: slot,
        response: response,
        notificationId: ref.read(answerIdProvider)(),
      );
      if (!_isCurrent(owner)) return;
      // Shown at once; the server's own view follows.
      state = _copy(today: _withAnswer(state.today ?? today, slot, response), busySlot: () => null);
      await _reloadToday(owner);
    } catch (error) {
      if (!_isCurrent(owner)) return;
      final failure = _failureOf(error);
      state = _copy(busySlot: () => null, answerFailure: () => failure, failedSlot: () => slot);
      // The plan changed under the patient: show the new one.
      if (failure == MedicinesFailure.gone) await load();
    }
  }

  /// "Did you go for your doctor visit?"
  Future<void> answerVisit(int followupId, {required bool visited}) async {
    final today = state.today;
    if (today == null || state.busySlot != null || state.busyVisit != null) return;
    final owner = _owner;
    state = _copy(
      busyVisit: () => followupId,
      answerFailure: () => null,
      failedSlot: () => null,
      failedVisit: () => null,
    );
    try {
      await _api.answerVisit(followupId, visited: visited);
      if (!_isCurrent(owner)) return;
      final current = state.today ?? today;
      state = _copy(
        today: MedicinesToday(
          day: current.day,
          doses: current.doses,
          visits: [
            for (final visit in current.visits)
              if (visit.id != followupId) visit,
          ],
          needsTimes: current.needsTimes,
        ),
        busyVisit: () => null,
      );
      await reload();
    } catch (error) {
      if (!_isCurrent(owner)) return;
      state = _copy(busyVisit: () => null, answerFailure: () => _failureOf(error), failedVisit: () => followupId);
    }
  }

  /// Saves the patient's reminder times, then loads again. Throws [MedicinesException] when they were not saved.
  Future<void> saveReminderTimes(Map<DoseSlot, String> times) async {
    final owner = _owner;
    try {
      await _api.saveReminderTimes(times);
    } catch (error) {
      throw MedicinesException(_failureOf(error));
    }
    if (!_isCurrent(owner)) return;
    await reload();
  }

  /// Today's view again after an answer. A load that began before the answer is waited for first, so its older
  /// view cannot replace this one.
  Future<void> _reloadToday((int, String?) owner) async {
    if (_running case final running?) await running;
    try {
      final today = await _api.today();
      if (_isCurrent(owner)) state = _copy(today: today);
    } catch (_) {
      // The answer is saved; the next load shows the server's view.
    }
  }

  static MedicinesToday _withAnswer(MedicinesToday today, DoseSlot slot, DoseResponse response) => MedicinesToday(
    day: today.day,
    doses: [
      for (final dose in today.doses)
        if (dose.slot != slot)
          dose
        else
          TodayDose(
            lineId: dose.lineId,
            name: dose.name,
            strength: dose.strength,
            slot: dose.slot,
            time: dose.time,
            amount: dose.amount,
            unit: dose.unit,
            food: dose.food,
            response: response,
            laterCount: dose.laterCount + (response == DoseResponse.taken ? 0 : 1),
            dueNow: response != DoseResponse.taken && dose.dueNow,
          ),
    ],
    visits: today.visits,
    needsTimes: today.needsTimes,
  );

  static MedicinesFailure _failureOf(Object? error) =>
      error is MedicinesException ? error.failure : MedicinesFailure.unavailable;

  MedicinesState _copy({
    MedicinePlan? plan,
    MedicinesToday? today,
    bool? loading,
    MedicinesFailure? Function()? failure,
    DoseSlot? Function()? busySlot,
    int? Function()? busyVisit,
    MedicinesFailure? Function()? answerFailure,
    DoseSlot? Function()? failedSlot,
    int? Function()? failedVisit,
  }) => MedicinesState(
    plan: plan ?? state.plan,
    today: today ?? state.today,
    loading: loading ?? state.loading,
    failure: failure != null ? failure() : state.failure,
    busySlot: busySlot != null ? busySlot() : state.busySlot,
    busyVisit: busyVisit != null ? busyVisit() : state.busyVisit,
    answerFailure: answerFailure != null ? answerFailure() : state.answerFailure,
    failedSlot: failedSlot != null ? failedSlot() : state.failedSlot,
    failedVisit: failedVisit != null ? failedVisit() : state.failedVisit,
  );
}
