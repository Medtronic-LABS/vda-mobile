import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/facilities/data/facilities_api.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

final facilitiesApiProvider = Provider<FacilitiesApi>((ref) => FacilitiesApi(ref.watch(apiClientProvider)));

final patientDirectoryControllerProvider = NotifierProvider<PatientDirectoryController, PatientDirectoryState>(
  PatientDirectoryController.new,
);

/// `directoryStatus` in the PWA (App.tsx:136): nothing asked yet, loading, shown, or failed.
enum DirectoryStatus { idle, loading, ready, error }

class PatientDirectoryState {
  const PatientDirectoryState({
    this.status = DirectoryStatus.idle,
    this.facilities = const [],
    this.schemes = const [],
    this.scope,
    this.error,
    this.nearYou = false,
  });

  final DirectoryStatus status;
  final List<Facility> facilities;
  final List<HealthScheme> schemes;

  /// The "district, state" line under the title. Null shows no line.
  final DirectoryScope? scope;

  /// The error card's text, in the language of the moment the load started.
  final String? error;

  /// The hospitals are sorted nearest first from the phone's position (not in the PWA).
  final bool nearYou;

  PatientDirectoryState copyWith({DirectoryStatus? status, String? Function()? error}) => PatientDirectoryState(
    status: status ?? this.status,
    facilities: facilities,
    schemes: schemes,
    scope: scope,
    error: error != null ? error() : this.error,
    nearYou: nearYou,
  );
}

/// The hospitals and schemes for the signed-in patient, copied from the PWA's `loadPatientDirectories`
/// (App.tsx:200-235, 337-342).
///
/// - Loaded at sign-in, whichever tab is open, and again when the patient's state or district changes.
/// - Opening the tab loads only if nothing was asked for this patient yet; Retry always loads again.
/// - Both lists are asked for together. If either fails, both lists are emptied and the error card is shown.
/// - A new patient starts empty, and a reply that comes back for an old patient is dropped.
///
/// The app shell keeps this listened to while a patient is signed in, so the load at sign-in happens even if the
/// tab is never opened, as in the PWA.
class PatientDirectoryController extends Notifier<PatientDirectoryState> {
  /// Changes when the patient changes (PWA `accountGenerationRef`). A change of district alone does not change it,
  /// as in the PWA: two loads can then run together, and the last one to finish is shown.
  int _generation = 0;

  /// The patient a load was already asked for (PWA `directoryLoadKeyRef`).
  String? _loadedFor;

  /// The phone's last position (rounded), sent with every load once known. Not in the PWA.
  RoundedPosition? _near;

  int _loadCall = 0;

  @override
  PatientDirectoryState build() {
    final userId = ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    _near = null;
    // The first load, started below, counts as asked: opening the tab meanwhile does not ask again.
    _loadedFor = userId;
    // A reply that ends after the app or the patient is gone must not touch this controller.
    ref.onDispose(() => _generation++);
    if (userId == null) return const PatientDirectoryState();

    // A new state or district for the same patient loads again, keeping what is shown until the reply (:337-342).
    ref.listen(authControllerProvider.select((auth) => (auth.user?.id, auth.user?.state, auth.user?.district)), (
      previous,
      next,
    ) {
      if (previous?.$1 == userId && next.$1 == userId) unawaited(load(force: true));
    });

    // The first load for this patient (:337-342). It cannot change the state while it is being built.
    final generation = _generation;
    Future.microtask(() async {
      if (generation == _generation) await load(force: true);
    });
    return const PatientDirectoryState();
  }

  /// Not in the PWA: the phone's position (found by DirectionsController when the app opens), then the list again
  /// nearest first if the position is new. The list is never kept waiting for it.
  Future<void> useNear(RoundedPosition near) async {
    if (ref.read(authControllerProvider).user == null || near == _near) return;
    _near = near;
    await load(force: true);
  }

  /// `loadPatientDirectories(force)` (App.tsx:200-228). Without [force], does nothing once this patient's
  /// lists were asked for.
  Future<void> load({bool force = false}) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    if (!force && _loadedFor == user.id) return;
    _loadedFor = user.id;
    final generation = _generation;
    // Not in the PWA: the last load asked for is shown, not the last to finish. The first load at sign-in and the
    // one with the phone's position (when the app opens) run together, and the position's must win.
    final call = ++_loadCall;
    final hi = ref.read(languageProvider) == 'hi';
    state = state.copyWith(status: DirectoryStatus.loading, error: () => null);
    final api = ref.read(facilitiesApiProvider);
    try {
      // Like Promise.all: the first failure ends the wait.
      final replies = await Future.wait<Object>([api.facilities(near: _near), api.schemes()], eagerError: true);
      if (generation != _generation || call != _loadCall) return;
      final facilities = replies[0] as FacilityDirectory;
      state = PatientDirectoryState(
        status: DirectoryStatus.ready,
        facilities: facilities.facilities,
        schemes: (replies[1] as SchemeDirectory).schemes,
        scope: facilities.scope,
        nearYou: facilities.nearest,
      );
    } catch (_) {
      if (generation != _generation || call != _loadCall) return;
      state = PatientDirectoryState(
        status: DirectoryStatus.error,
        scope: DirectoryScope(state: user.state, district: user.district),
        error: hi
            ? 'अभी अस्पताल और योजना की जानकारी उपलब्ध नहीं है। कृपया बाद में फिर कोशिश करें।'
            : 'Facility and scheme information is currently unavailable. Please try again later.',
      );
    }
  }
}
