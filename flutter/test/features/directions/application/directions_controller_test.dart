import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

import '../../../helpers/test_fakes.dart';
import '../directions_samples.dart';

/// A signed-in patient who can change, as when someone else signs in on the phone.
class _SwitchableAuth extends AuthController {
  _SwitchableAuth(this.initial);

  final UserProfile? initial;

  @override
  AuthState build() => initial == null ? const AuthState(AuthPhase.signedOut) : AuthState(AuthPhase.signedIn, initial);

  void become(UserProfile? user) =>
      state = user == null ? const AuthState(AuthPhase.signedOut) : AuthState(AuthPhase.signedIn, user);
}

/// The village from the phone's location only: no village question since 21 Dec 2026.
void main() {
  late FakeDirectionsApi api;
  late FakeDeviceLocation location;
  late FakeFacilitiesApi facilities;
  final user = UserProfile.fromJson(userJson());
  final other = UserProfile.fromJson(userJson(id: 'user-2'));
  const mohna = DirectionsVillage(code: '63582', name: 'Mohna', nameHi: 'मोहना', block: 'Ballabgarh');
  const mohnaPhone = RoundedPosition(28.222, 77.449, accuracyM: 30);

  setUp(() {
    api = FakeDirectionsApi();
    location = FakeDeviceLocation();
    facilities = FakeFacilitiesApi();
    api.onNearby = (_) => harphalaNearby;
    api.onDirections = (need, facilityId) => harphalaAnswer(emergency: need == DirectionsNeed.emergency);
  });

  ProviderContainer makeContainer({UserProfile? signedIn, bool signedOut = false}) {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _SwitchableAuth(signedOut ? null : signedIn ?? user)),
        directionsApiProvider.overrideWithValue(api),
        deviceLocationProvider.overrideWithValue(location),
        facilitiesApiProvider.overrideWithValue(facilities),
        languageProvider.overrideWith(() => FixedLanguageController('hi')),
      ],
    );
    addTearDown(container.dispose);
    container.listen(directionsControllerProvider, (_, _) {});
    return container;
  }

  DirectionsState read(ProviderContainer container) => container.read(directionsControllerProvider);
  DirectionsController controllerOf(ProviderContainer container) =>
      container.read(directionsControllerProvider.notifier);

  /// Signed in in Harphala, location allowed: the village is found at sign-in.
  Future<ProviderContainer> inHarphala() async {
    location.position = harphalaPhone;
    api.onLocate = (_) => harphala;
    final container = makeContainer();
    await settle();
    return container;
  }

  test(
    'at sign-in, if location was allowed before: the phone\'s village, without asking, and the centres near it',
    () async {
      location.position = harphalaPhone;
      api.onLocate = (_) => harphala;
      final container = makeContainer();
      expect(read(container).location, LocationStatus.finding);
      await settle();

      final state = read(container);
      expect(location.asks, [false]);
      expect((state.location, state.village), (LocationStatus.found, harphala));
      expect(api.located, [harphalaPhone]);
      expect(api.nearbyAsked, ['63510']);
      expect(state.nearbyStatus, NearbyStatus.ready);
      expect(state.nearby.first.id, 'FBD-072');
      expect(state.trips.find(id: 'HOSP6G02634', name: '')?.id, 'FBD-083');
      // The hospital list is sorted from the same position (straight-line).
      expect(facilities.sentNear, contains(harphalaPhone));
    },
  );

  test('not allowed yet: says so; Android is asked once by the app itself, then only on the patient\'s tap', () async {
    final container = makeContainer();
    await settle();
    expect(read(container).location, LocationStatus.notAllowed);
    expect(location.asks, [false]);

    final controller = controllerOf(container);
    await controller.locate(ask: true); // the app opens
    await controller.locate(ask: true); // the Hospitals tab opens
    expect(location.asks, [false, true, false]); // a "Don't allow" is respected
    expect(read(container).location, LocationStatus.notAllowed);

    location.onAllow = harphalaPhone; // the patient taps "Allow location", and allows it
    api.onLocate = (_) => harphala;
    await controller.fixLocation();
    expect(location.asks.last, isTrue);
    expect((read(container).location, read(container).village), (LocationStatus.found, harphala));
  });

  test('location off, "Don\'t allow" for good, or "approximate": the button opens the settings that fix it', () async {
    location.without = LocationProblem.off;
    final container = makeContainer();
    await settle();
    final controller = controllerOf(container);
    expect(read(container).location, LocationStatus.off);
    await controller.fixLocation();
    expect(location.settingsOpened, [LocationProblem.off]);

    location.without = LocationProblem.blocked;
    await controller.locate();
    expect(read(container).location, LocationStatus.blocked);
    await controller.fixLocation();
    expect(location.settingsOpened.last, LocationProblem.blocked); // this app's settings

    // Android's "approximate" (about 2 km) cannot tell villages apart: not sent to find one.
    location.position = const RoundedPosition(28.222, 77.449, accuracyM: 2000);
    await controller.locate();
    expect(read(container).location, LocationStatus.rough);
    expect(api.located, isEmpty);
    await settle();
    expect(facilities.sentNear.last, const RoundedPosition(28.222, 77.449)); // the list still nearest first
    await controller.fixLocation();
    expect(location.settingsOpened, [LocationProblem.off, LocationProblem.blocked, LocationProblem.blocked]);
  });

  test('outside the villages, or the server down: why, and no village; trying again can find it', () async {
    location.position = mohnaPhone;
    final container = makeContainer();
    await settle(); // onLocate gives null: the city, another district
    expect((read(container).location, read(container).village), (LocationStatus.outside, null));

    api.onLocate = (_) => throw StateError('offline');
    await controllerOf(container).locate();
    expect(read(container).location, LocationStatus.failed);

    api.onLocate = (_) => mohna;
    await controllerOf(container).fixLocation(); // "Try again"
    expect((read(container).location, read(container).village), (LocationStatus.found, mohna));
  });

  test('a village found stays when a later look finds nothing (no signal); a new village replaces it', () async {
    final container = await inHarphala();
    final controller = controllerOf(container);

    location
      ..position = null
      ..without = LocationProblem.notFound;
    await controller.locate();
    expect((read(container).location, read(container).village), (LocationStatus.found, harphala));
    api.onLocate = (_) => throw StateError('offline');
    location.position = harphalaPhone;
    await controller.locate();
    expect(read(container).village, harphala);

    location.position = mohnaPhone;
    api.onLocate = (_) => mohna;
    await controller.locate();
    expect(read(container).village, mohna);
    expect(api.nearbyAsked.last, '63582');

    api.onLocate = (_) => null; // left the villages we cover
    await controller.locate();
    expect((read(container).location, read(container).village), (LocationStatus.outside, null));
    expect(read(container).nearby, isEmpty);
  });

  test('one look at a time: asked to ask meanwhile, Android is asked after it, unless the village was found', () async {
    final pending = Completer<DirectionsVillage?>();
    location.position = mohnaPhone;
    api.onLocate = (_) => pending.future;
    final container = makeContainer();
    await settle(); // the look at sign-in waits for the server
    final asking = controllerOf(container).locate(ask: true);
    pending.complete(null);
    await asking;
    expect(location.asks, [false, true]);

    final found = Completer<DirectionsVillage?>();
    api.onLocate = (_) => found.future;
    final again = makeContainer(signedIn: other);
    await settle();
    final asked = location.asks.length;
    final waiting = controllerOf(again).locate(ask: true);
    found.complete(mohna);
    await waiting;
    expect(location.asks.length, asked); // found without asking: no question
    expect(read(again).village, mohna);
  });

  test('a failed nearby load shows an error, and trying again can succeed', () async {
    api.onNearby = (_) => throw StateError('offline');
    final container = await inHarphala();
    expect(read(container).nearbyStatus, NearbyStatus.error);

    api.onNearby = (_) => harphalaNearby;
    await controllerOf(container).loadNearby();
    expect(read(container).nearbyStatus, NearbyStatus.ready);
  });

  test('an answer is asked once and kept; a failed one is asked again', () async {
    final container = await inHarphala();
    final controller = controllerOf(container);

    final first = controller.answer(need: DirectionsNeed.emergency);
    expect(identical(first, controller.answer(need: DirectionsNeed.emergency)), isTrue);
    expect((await first).emergency, isTrue);
    expect(api.asked.single, (
      need: DirectionsNeed.emergency,
      villageCode: '63510',
      facilityId: null,
      includePrivate: false,
    ));

    api.onDirections = (need, facilityId) => throw StateError('offline');
    await expectLater(controller.answer(need: DirectionsNeed.hospital), throwsStateError);
    await settle();
    api.onDirections = (need, facilityId) => harphalaAnswer(emergency: false);
    expect((await controller.answer(need: DirectionsNeed.hospital)).status, DirectionsStatus.ok);
    expect(api.asked.where((call) => call.need == DirectionsNeed.hospital), hasLength(2));
  });

  test('the private switch is sent with the next answer', () async {
    final container = await inHarphala();
    final controller = controllerOf(container)..setIncludePrivate(true);
    expect(read(container).includePrivate, isTrue);
    await controller.answer(need: DirectionsNeed.hospital, facilityId: 'FBD-084');
    expect(api.asked.single.includePrivate, isTrue);
    expect(api.asked.single.facilityId, 'FBD-084');
  });

  test('without a village there is no answer', () async {
    final container = makeContainer();
    await settle();
    await expectLater(controllerOf(container).answer(need: DirectionsNeed.routine), throwsStateError);
    expect(api.asked, isEmpty);
  });

  test('a new patient starts empty, and a reply for the earlier patient is dropped', () async {
    final nearby = Completer<NearbyCentres>();
    api.onNearby = (_) => nearby.future;
    final container = await inHarphala();
    expect(read(container).nearbyStatus, NearbyStatus.loading);

    api.onLocate = (_) => null;
    (container.read(authControllerProvider.notifier) as _SwitchableAuth).become(other);
    container.read(directionsControllerProvider);
    nearby.complete(harphalaNearby);
    await settle();
    final state = read(container);
    expect(state.village, isNull);
    expect(state.nearby, isEmpty);
  });

  test('signed out: the phone is not asked', () async {
    final container = makeContainer(signedOut: true);
    await settle();
    await controllerOf(container).locate(ask: true);
    expect(location.asks, isEmpty);
    expect(read(container).village, isNull);
  });
}
