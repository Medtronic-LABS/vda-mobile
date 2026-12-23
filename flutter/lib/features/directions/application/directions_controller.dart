import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/directions/data/directions_api.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_rules.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';

final directionsApiProvider = Provider<DirectionsApi>((ref) => DirectionsApi(ref.watch(apiClientProvider)));

final directionsControllerProvider = NotifierProvider<DirectionsController, DirectionsState>(DirectionsController.new);

/// The nearby list: not asked yet, loading, shown, or failed.
enum NearbyStatus { idle, loading, ready, error }

/// Where the patient is, from the phone's location only (21 Dec 2026, Harish: no village question; the app gets the
/// location when it opens, like other apps):
/// - [finding]: asking the phone, or the server, now.
/// - [found]: the village the phone is in ([DirectionsState.village]).
/// - [off]: the phone's location is switched off.
/// - [notAllowed]: the app may not use it yet; Android can still ask.
/// - [blocked]: "Don't allow" for good; only the phone's settings can change it.
/// - [rough]: Android's "approximate" location (about 2 km) cannot tell villages apart.
/// - [outside]: not in or near a village we cover (the city, another district).
/// - [failed]: no position in time, or the server could not be reached.
enum LocationStatus { finding, found, off, notAllowed, blocked, rough, outside, failed }

class DirectionsState {
  const DirectionsState({
    this.location = LocationStatus.finding,
    this.village,
    this.nearbyStatus = NearbyStatus.idle,
    this.nearby = const [],
    this.includePrivate = false,
    this.catalogue = ServiceCatalogue.empty,
    this.villagePoint,
    this.homeCentres = const [],
  });

  final LocationStatus location;

  /// The village the phone is in. Kept for this run of the app only, never on the phone.
  final DirectionsVillage? village;
  final NearbyStatus nearbyStatus;

  /// Every centre near [village], nearest first.
  final List<CentreTrip> nearby;

  /// The Hospitals tab's switch: government centres only (default), or private hospitals too.
  final bool includePrivate;

  /// The services the patient can search for, from the last nearby list.
  final ServiceCatalogue catalogue;

  /// The village's point, where the service map starts.
  final GeoPoint? villagePoint;

  /// The village's own sub-centre and its PHC, from Dr. Garima's list; empty when the village is not on it.
  final List<String> homeCentres;

  TripIndex get trips => TripIndex(nearby);

  /// [homeCentres] as centres of [nearby], the sub-centre first.
  List<CentreTrip> get home => [for (final id in homeCentres) ?centreById(id)];

  /// A centre near the village, by its id ("FBD-063"), or null.
  CentreTrip? centreById(String? id) => id == null ? null : nearby.where((centre) => centre.id == id).firstOrNull;

  DirectionsState copyWith({
    LocationStatus? location,
    DirectionsVillage? Function()? village,
    NearbyStatus? nearbyStatus,
    List<CentreTrip>? nearby,
    bool? includePrivate,
    ServiceCatalogue? catalogue,
    GeoPoint? Function()? villagePoint,
    List<String>? homeCentres,
  }) => DirectionsState(
    location: location ?? this.location,
    village: village != null ? village() : this.village,
    nearbyStatus: nearbyStatus ?? this.nearbyStatus,
    nearby: nearby ?? this.nearby,
    includePrivate: includePrivate ?? this.includePrivate,
    catalogue: catalogue ?? this.catalogue,
    villagePoint: villagePoint != null ? villagePoint() : this.villagePoint,
    homeCentres: homeCentres ?? this.homeCentres,
  );
}

/// The patient's village, from the phone's location, and the centres near it. Not in the PWA.
///
/// - The app asks for the location once when it opens (AppShell); without an answer it shows a card with one button
///   that fixes the reason ("Allow location", "Turn on location", "Open settings"). Nothing asks for a village.
/// - Once the village is known, the centres near it are loaded, nearest first, for the hospital lists.
/// - Answers are kept for the session, so opening the same answer again is instant and works with a weak signal. A
///   failed answer is not kept: trying again asks again.
/// - A new patient starts empty, and a reply that comes back for an earlier patient is dropped.
class DirectionsController extends Notifier<DirectionsState> {
  /// Android's "approximate" location is less exact than this: too rough to tell villages apart. The server uses the
  /// same limit (answers.py ROUGH_M) and gets the same rounded accuracy.
  static const roughM = 1500.0;

  int _generation = 0;
  String? _userId;
  final Map<String, Future<DirectionsAnswer>> _answers = {};

  /// The app asked Android by itself in this sign-in: it does not ask again unless the patient taps the button.
  bool _askedByItself = false;

  Future<void>? _locating;
  bool _askAfter = false;

  DirectionsApi get _api => ref.read(directionsApiProvider);

  @override
  DirectionsState build() {
    _userId = ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    ++_generation;
    _answers.clear();
    _askedByItself = false;
    _locating = null;
    _askAfter = false;
    ref.onDispose(() => _generation++);
    if (_userId == null) return const DirectionsState();
    // If location was allowed before, the village without asking anything; the app asks when it opens (AppShell).
    Future.microtask(locate);
    return const DirectionsState();
  }

  /// Finds the village the phone is in. With [ask], Android asks "allow location?" if the app has not asked by itself
  /// in this sign-in. One search at a time: a call meanwhile waits for it (and asks after it, if it should ask).
  Future<void> locate({bool ask = false}) {
    if (_userId == null) return Future.value();
    final running = _locating;
    if (running != null) {
      if (ask && !_askedByItself) _askAfter = true;
      return running;
    }
    final generation = _generation;
    final done = () async {
      var asking = ask;
      while (true) {
        final askNow = asking && !_askedByItself && !ref.read(deviceLocationProvider).asked;
        if (asking) _askedByItself = true;
        await _locateOnce(ask: askNow, generation: generation);
        // Asked for while this one ran: ask now, unless the village was found without asking.
        final again = _askAfter && generation == _generation && state.location != LocationStatus.found;
        _askAfter = false;
        if (!again) break;
        asking = true;
      }
    }();
    _locating = done;
    return done.whenComplete(() {
      if (generation == _generation) _locating = null;
    });
  }

  /// The card's button: asks Android again (the patient's own tap), or opens the settings that fix the reason. Back
  /// from the settings, the app looks again by itself (AppShell, when the app shows).
  Future<void> fixLocation() async {
    final device = ref.read(deviceLocationProvider);
    switch (state.location) {
      case LocationStatus.notAllowed:
        final generation = _generation;
        await _locating;
        if (generation != _generation) return;
        await _locateOnce(ask: true, generation: generation);
      case LocationStatus.off:
        await device.openSettings(LocationProblem.off);
      case LocationStatus.blocked:
      case LocationStatus.rough:
        await device.openSettings(LocationProblem.blocked);
      case LocationStatus.outside:
      case LocationStatus.failed:
        await locate();
      case LocationStatus.finding:
      case LocationStatus.found:
        return;
    }
  }

  Future<void> _locateOnce({required bool ask, required int generation}) async {
    if (state.village == null) state = state.copyWith(location: LocationStatus.finding);
    final device = ref.read(deviceLocationProvider);
    final near = await device.current(ask: ask);
    if (generation != _generation) return;
    if (near == null) {
      final problem = switch (device.problem) {
        LocationProblem.off => LocationStatus.off,
        LocationProblem.notAllowed => LocationStatus.notAllowed,
        LocationProblem.blocked => LocationStatus.blocked,
        LocationProblem.notFound || null => LocationStatus.failed,
      };
      // No new position, but the village found earlier: the patient is most likely still there.
      if (problem == LocationStatus.failed && state.village != null) {
        state = state.copyWith(location: LocationStatus.found);
        return;
      }
      _clear(problem);
      return;
    }
    // The hospital list too, nearest first (straight-line), whether or not a village is found.
    unawaited(ref.read(patientDirectoryControllerProvider.notifier).useNear(near));
    if ((near.accuracyM ?? 0) > roughM) {
      _clear(LocationStatus.rough);
      return;
    }
    final DirectionsVillage? here;
    try {
      here = await _api.locate(near);
    } catch (_) {
      if (generation != _generation) return;
      if (state.village != null) {
        state = state.copyWith(location: LocationStatus.found);
      } else {
        _clear(LocationStatus.failed);
      }
      return;
    }
    if (generation != _generation) return;
    if (here == null) {
      _clear(LocationStatus.outside);
      return;
    }
    if (here == state.village) {
      state = state.copyWith(location: LocationStatus.found);
      return;
    }
    _answers.clear();
    state = state.copyWith(
      location: LocationStatus.found,
      village: () => here,
      nearby: const [],
      nearbyStatus: NearbyStatus.idle,
      villagePoint: () => null,
      homeCentres: const [],
    );
    await loadNearby();
  }

  /// No village: back to the straight-line list from the phone (or the registered area), with [location] saying why.
  void _clear(LocationStatus location) {
    if (state.village != null) _answers.clear();
    state = DirectionsState(location: location, includePrivate: state.includePrivate);
  }

  Future<void> loadNearby() async {
    final village = state.village;
    if (village == null) return;
    final generation = _generation;
    state = state.copyWith(nearbyStatus: NearbyStatus.loading);
    try {
      final nearby = await _api.nearby(village.code);
      if (generation != _generation || state.village != village) return;
      state = state.copyWith(
        nearbyStatus: NearbyStatus.ready,
        nearby: nearby.centres,
        catalogue: nearby.catalogue,
        villagePoint: () => nearby.villagePoint,
        homeCentres: nearby.homeCentres,
      );
    } catch (_) {
      if (generation != _generation || state.village != village) return;
      state = state.copyWith(nearbyStatus: NearbyStatus.error);
    }
  }

  void setIncludePrivate(bool value) => state = state.copyWith(includePrivate: value);

  /// The nearest centre for [need] from the patient's village, or one chosen centre ([facilityId]).
  Future<DirectionsAnswer> answer({required DirectionsNeed need, String? facilityId}) {
    final village = state.village;
    if (village == null) return Future.error(StateError('No village found yet'));
    final key = '${village.code}|${need.name}|${facilityId ?? ''}|${state.includePrivate}';
    return _answers.putIfAbsent(key, () {
      final future = _api.directions(
        need: need,
        villageCode: village.code,
        facilityId: facilityId,
        includePrivate: state.includePrivate,
      );
      // A failed answer is forgotten, so trying again asks again. (A block body: returning the failed future here
      // would report its error a second time.)
      unawaited(
        future.then<void>(
          (_) {},
          onError: (Object _) {
            _answers.remove(key);
          },
        ),
      );
      return future;
    });
  }
}
