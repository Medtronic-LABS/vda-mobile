import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

import '../../../helpers/test_fakes.dart';

/// A signed-in patient that the test can change or sign out.
class _Auth extends AuthController {
  _Auth(this.initial);

  final UserProfile initial;

  @override
  AuthState build() => AuthState(AuthPhase.signedIn, initial);

  void become(UserProfile? user) =>
      state = user == null ? const AuthState(AuthPhase.signedOut) : AuthState(AuthPhase.signedIn, user);
}

void main() {
  late FakeFacilitiesApi api;
  late FakeDeviceLocation location;
  final user = UserProfile.fromJson(userJson());

  FacilityDirectory directory(String district, List<String> names) => FacilityDirectory(
    scope: DirectoryScope(state: 'Haryana', district: district),
    facilities: [for (final name in names) Facility(id: name, name: name)],
  );

  ProviderContainer makeContainer({String lang = 'hi'}) {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _Auth(user)),
        facilitiesApiProvider.overrideWithValue(api),
        deviceLocationProvider.overrideWithValue(location),
        languageProvider.overrideWith(() => FixedLanguageController(lang)),
      ],
    );
    addTearDown(container.dispose);
    // The app shell keeps it listened to while a patient is signed in.
    container.listen(patientDirectoryControllerProvider, (_, _) {});
    return container;
  }

  PatientDirectoryState read(ProviderContainer container) => container.read(patientDirectoryControllerProvider);

  setUp(() {
    location = FakeDeviceLocation();
    api = FakeFacilitiesApi();
    api.onFacilities = () => directory('Faridabad', ['BK Civil Hospital']);
    api.onSchemes = () => const SchemeDirectory(
      schemes: [HealthScheme(id: 's-1', name: 'PM-JAY')],
    );
  });

  test('both lists load at sign-in, with the area the server matched (App.tsx:337-342)', () async {
    final container = makeContainer();
    await settle();

    final state = read(container);
    expect(state.status, DirectoryStatus.ready);
    expect([api.facilityCalls, api.schemeCalls], [1, 1]);
    expect(state.facilities.single.name, 'BK Civil Hospital');
    expect(state.schemes.single.name, 'PM-JAY');
    expect(state.scope, const DirectoryScope(state: 'Haryana', district: 'Faridabad'));
    expect(state.error, isNull);
  });

  test('opening the tab does not load again; Retry does (App.tsx:200-205, 1463-1466)', () async {
    final container = makeContainer();
    await settle();
    final controller = container.read(patientDirectoryControllerProvider.notifier);

    await controller.load();
    expect(api.facilityCalls, 1);
    await controller.load(force: true);
    expect([api.facilityCalls, api.schemeCalls], [2, 2]);
  });

  test('while loading again: "loading", no error, and the old lists and area kept', () async {
    final container = makeContainer();
    await settle();
    final gate = Completer<FacilityDirectory>();
    api.onFacilities = () => gate.future;

    unawaited(container.read(patientDirectoryControllerProvider.notifier).load(force: true));
    await settle();
    final state = read(container);
    expect(state.status, DirectoryStatus.loading);
    expect(state.scope?.district, 'Faridabad');
    expect(state.facilities, hasLength(1));

    gate.complete(directory('Faridabad', ['New Hospital']));
    await settle();
    expect(read(container).facilities.single.name, 'New Hospital');
  });

  test('a failure empties both lists and shows the Hindi error with the registered area (App.tsx:219-227)', () async {
    api.onSchemes = () => throw Exception('500');
    final container = makeContainer();
    await settle();

    final state = read(container);
    expect(state.status, DirectoryStatus.error);
    expect(state.facilities, isEmpty);
    expect(state.schemes, isEmpty);
    expect(state.scope, const DirectoryScope(state: 'Haryana', district: 'Faridabad'));
    expect(state.error, 'अभी अस्पताल और योजना की जानकारी उपलब्ध नहीं है। कृपया बाद में फिर कोशिश करें।');
  });

  test('the error is in English when the app is', () async {
    api.onFacilities = () => throw Exception('offline');
    final container = makeContainer(lang: 'en');
    await settle();
    expect(read(container).error, 'Facility and scheme information is currently unavailable. Please try again later.');
  });

  test('like Promise.all, the first failure ends the wait', () async {
    final never = Completer<SchemeDirectory>();
    api.onSchemes = () => never.future;
    api.onFacilities = () => throw Exception('500');
    final container = makeContainer();
    await settle();
    expect(read(container).status, DirectoryStatus.error);
  });

  test('a new district for the same patient loads again (App.tsx:337-342)', () async {
    final container = makeContainer();
    await settle();
    api.onFacilities = () => directory('Gurugram', ['Civil Hospital Gurugram']);

    (container.read(authControllerProvider.notifier) as _Auth).become(
      UserProfile.fromJson({...userJson(), 'district': 'Gurugram'}),
    );
    await settle();
    expect(api.facilityCalls, 2);
    expect(read(container).scope?.district, 'Gurugram');
    expect(read(container).facilities.single.name, 'Civil Hospital Gurugram');
  });

  test('a new patient starts empty, and the old patient\'s late reply is dropped (App.tsx:142-198, 217)', () async {
    final gate = Completer<FacilityDirectory>();
    api.onFacilities = () => gate.future;
    final container = makeContainer();
    await settle();
    expect(read(container).status, DirectoryStatus.loading);

    api.onFacilities = () => directory('Faridabad', ['For user 2']);
    (container.read(authControllerProvider.notifier) as _Auth).become(UserProfile.fromJson(userJson(id: 'user-2')));
    await settle();
    expect(read(container).facilities.single.name, 'For user 2');

    gate.complete(directory('Faridabad', ['For user 1']));
    await settle();
    expect(read(container).facilities.single.name, 'For user 2');
  });

  test('after sign-out nothing is shown or loaded', () async {
    final container = makeContainer();
    await settle();
    (container.read(authControllerProvider.notifier) as _Auth).become(null);
    await settle();

    final state = read(container);
    expect(state.status, DirectoryStatus.idle);
    expect(state.facilities, isEmpty);
    expect(state.scope, isNull);
    await container.read(patientDirectoryControllerProvider.notifier).load(force: true);
    expect(api.facilityCalls, 1);
  });

  group('not in the PWA: nearest first from the phone', () {
    const near = RoundedPosition(28.222, 77.449);

    setUp(() {
      api.onFacilities = () => FacilityDirectory(
        scope: const DirectoryScope(state: 'Haryana', district: 'Faridabad'),
        facilities: const [Facility(id: 'mohna', name: 'PHC Mohna', distanceKm: 0.8)],
        nearest: api.sentNear.last != null,
      );
    });

    test(
      'at sign-in: the list for the registered area; the phone\'s position, once found, loads it nearest first',
      () async {
        location.position = near;
        final container = makeContainer();
        await settle();
        // The list itself never asks for the location: the app does that when it opens (DirectionsController).
        expect(location.asks, isEmpty);
        expect(api.sentNear, [null]);

        await container.read(patientDirectoryControllerProvider.notifier).useNear(near);
        expect(api.sentNear, [null, near]);
        expect(read(container).nearYou, isTrue);
        expect(read(container).facilities.single.distanceKm, 0.8);
      },
    );

    test('without a position nothing changes: one load, the registered area', () async {
      final container = makeContainer();
      await settle();

      expect(api.sentNear, [null]);
      expect(read(container).nearYou, isFalse);
      expect(read(container).status, DirectoryStatus.ready);
    });

    test('the same position does not load again; a new one does', () async {
      final container = makeContainer();
      await settle();
      final controller = container.read(patientDirectoryControllerProvider.notifier);

      await controller.useNear(near);
      await controller.useNear(near);
      expect(api.facilityCalls, 2); // same position: no new load

      await controller.useNear(const RoundedPosition(28.274, 77.263));
      expect(api.sentNear.last, const RoundedPosition(28.274, 77.263));
    });

    test('not in the PWA: the newest load is shown, not the last to finish (the position\'s list wins)', () async {
      final slow = Completer<FacilityDirectory>();
      api.onFacilities = () => api.sentNear.last == null
          ? slow.future
          : const FacilityDirectory(
              scope: DirectoryScope(state: 'Haryana', district: 'Faridabad'),
              facilities: [Facility(id: 'mohna', name: 'PHC Mohna', distanceKm: 0.8)],
              nearest: true,
            );
      final container = makeContainer();
      await settle(); // the sign-in load waits
      await container.read(patientDirectoryControllerProvider.notifier).useNear(near);
      expect(read(container).nearYou, isTrue);

      slow.complete(
        const FacilityDirectory(
          facilities: [Facility(id: 'all', name: 'All')],
        ),
      );
      await settle();
      expect(read(container).nearYou, isTrue);
      expect(read(container).facilities.single.id, 'mohna');
    });
  });
}
