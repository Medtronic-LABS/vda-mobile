import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

import '../../../helpers/test_fakes.dart';

/// Signed in as [user]; [switchTo] changes the account, as signing in as someone else does.
class _SwitchableAuth extends AuthController {
  _SwitchableAuth(this.user);

  UserProfile? user;

  @override
  AuthState build() => AuthState(AuthPhase.signedIn, user);

  void switchTo(UserProfile? next) => state = AuthState(next == null ? AuthPhase.signedOut : AuthPhase.signedIn, next);
}

void main() {
  late FakeMedicinesApi api;
  late int answerIds;
  final user = UserProfile.fromJson(userJson());

  ProviderContainer makeContainer({UserProfile? signedIn}) {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _SwitchableAuth(signedIn ?? user)),
        medicinesApiProvider.overrideWithValue(api),
        answerIdProvider.overrideWithValue(() => 'tap-${++answerIds}'),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    api = FakeMedicinesApi(plan: samplePlan(), today: sampleToday());
    answerIds = 0;
  });

  MedicinesController controllerOf(ProviderContainer container) => container.read(medicinesControllerProvider.notifier);

  group('load', () {
    test('loads the plan and today together', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      final state = container.read(medicinesControllerProvider);
      expect(state.loaded, isTrue);
      expect(state.loading, isFalse);
      expect(state.failure, isNull);
      expect(state.plan?.prescriptionId, 12);
      expect(state.today?.slots.map((s) => s.slot), [DoseSlot.morning, DoseSlot.night]);
    });

    test('a caller that asks while a load runs waits for the same load: one call each', () async {
      final wait = Completer<MedicinePlan>();
      api.onPlan = () => wait.future;
      final container = makeContainer();
      final first = controllerOf(container).load();
      final second = controllerOf(container).load();
      expect(container.read(medicinesControllerProvider).loading, isTrue);
      var secondDone = false;
      unawaited(second.then((_) => secondDone = true));
      await Future<void>.delayed(Duration.zero);
      expect(secondDone, isFalse, reason: 'the second caller waits for the data');

      wait.complete(samplePlan());
      await Future.wait([first, second]);
      expect([api.planCalls, api.todayCalls], [1, 1]);
      expect(container.read(medicinesControllerProvider).loaded, isTrue);

      await controllerOf(container).load();
      expect(api.planCalls, 2, reason: 'a later load asks again');
    });

    test('a failed load keeps what was shown and says why; the next one clears it', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      api.onToday = () => throw const MedicinesException(MedicinesFailure.network);
      await controllerOf(container).load();
      var state = container.read(medicinesControllerProvider);
      expect(state.failure, MedicinesFailure.network);
      expect(state.loaded, isTrue, reason: 'still shown');
      expect(state.loading, isFalse);

      api.onToday = sampleToday;
      await controllerOf(container).load();
      state = container.read(medicinesControllerProvider);
      expect(state.failure, isNull);
    });

    test('an unexpected error is "unavailable"', () async {
      api.onPlan = () => throw StateError('boom');
      final container = makeContainer();
      await controllerOf(container).load();
      expect(container.read(medicinesControllerProvider).failure, MedicinesFailure.unavailable);
    });

    test('signed out: nothing is asked', () async {
      final container = makeContainer();
      (container.read(authControllerProvider.notifier) as _SwitchableAuth).switchTo(null);
      await controllerOf(container).load();
      expect(api.planCalls, 0);
    });

    test('another account starts empty, and an answer for the earlier account is not shown', () async {
      final wait = Completer<MedicinePlan>();
      api.onPlan = () => wait.future;
      final container = makeContainer();
      final load = controllerOf(container).load();
      (container.read(authControllerProvider.notifier) as _SwitchableAuth).switchTo(
        UserProfile.fromJson(userJson(id: 'user-2')),
      );
      wait.complete(samplePlan());
      await load;
      final state = container.read(medicinesControllerProvider);
      expect(state.plan, isNull);
      expect(state.loading, isFalse);
    });
  });

  group('answers', () {
    test('"Taken" is sent for today\'s day with a new tap id, shown at once, then today is read again', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      api.onToday = () => sampleToday(morning: DoseResponse.taken);
      await controllerOf(container).answer(DoseSlot.morning, DoseResponse.taken);

      expect(api.answers.single, (
        day: '2026-12-28',
        slot: DoseSlot.morning,
        response: DoseResponse.taken,
        notificationId: 'tap-1',
      ));
      final state = container.read(medicinesControllerProvider);
      expect(state.busySlot, isNull);
      expect(state.today?.slots.first.taken, isTrue);
      expect(state.today?.slots.first.dueNow, isFalse);
      expect(api.todayCalls, 2);
    });

    test('while one answer is on its way, another tap is ignored', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      final first = controllerOf(container).answer(DoseSlot.morning, DoseResponse.later);
      expect(container.read(medicinesControllerProvider).busySlot, DoseSlot.morning);
      await controllerOf(container).answer(DoseSlot.night, DoseResponse.taken);
      await first;
      expect(api.answers.map((a) => a.slot), [DoseSlot.morning]);
    });

    test('a failed answer says why on that time of day and changes nothing', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      api.answerError = const MedicinesException(MedicinesFailure.refused);
      await controllerOf(container).answer(DoseSlot.morning, DoseResponse.taken);
      final state = container.read(medicinesControllerProvider);
      expect(state.answerFailure, MedicinesFailure.refused);
      expect(state.failedSlot, DoseSlot.morning);
      expect(state.busySlot, isNull);
      expect(state.today?.slots.first.taken, isFalse);
    });

    test('"gone" (the plan changed) loads the new plan', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      api.answerError = const MedicinesException(MedicinesFailure.gone, status: 404);
      await controllerOf(container).answer(DoseSlot.morning, DoseResponse.taken);
      expect(api.planCalls, 2);
    });

    test('an answer after a load that began before it is not replaced by that older load', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      final wait = Completer<MedicinesToday>();
      api.onToday = () => wait.future;
      final olderLoad = controllerOf(container).load(); // began before the tap, carries the old view
      final answer = controllerOf(container).answer(DoseSlot.morning, DoseResponse.taken);
      await Future<void>.delayed(Duration.zero);
      wait.complete(sampleToday());
      api.onToday = () => sampleToday(morning: DoseResponse.taken);
      await Future.wait([olderLoad, answer]);
      expect(container.read(medicinesControllerProvider).today?.slots.first.taken, isTrue);
    });

    test('a visit answer is sent, the card goes, and everything loads again', () async {
      api.onToday = () =>
          sampleToday(visits: const [TodayVisit(id: 7, isTest: false, dueDate: '2026-12-26', askIfDone: true)]);
      final container = makeContainer();
      await controllerOf(container).load();
      api.onToday = sampleToday;
      await controllerOf(container).answerVisit(7, visited: true);
      expect(api.visits.single, (followupId: 7, visited: true));
      expect(container.read(medicinesControllerProvider).today?.visits, isEmpty);
      expect([api.planCalls, api.todayCalls], [2, 2]);
    });

    test('a failed visit answer keeps the card and says why on it', () async {
      api.onToday = () =>
          sampleToday(visits: const [TodayVisit(id: 7, isTest: false, dueDate: '2026-12-26', askIfDone: true)]);
      final container = makeContainer();
      await controllerOf(container).load();
      api.visitError = const MedicinesException(MedicinesFailure.network);
      await controllerOf(container).answerVisit(7, visited: false);
      final state = container.read(medicinesControllerProvider);
      expect(state.failedVisit, 7);
      expect(state.answerFailure, MedicinesFailure.network);
      expect(state.today?.visits.single.id, 7);
    });
  });

  group('reminder times', () {
    test('saved times are sent, then a fresh load shows them', () async {
      final container = makeContainer();
      await controllerOf(container).load();
      api.onPlan = () => samplePlan(timesChosen: {DoseSlot.morning});
      await controllerOf(container).saveReminderTimes({DoseSlot.morning: '07:00'});
      expect(api.savedTimes.single, {DoseSlot.morning: '07:00'});
      expect(container.read(medicinesControllerProvider).plan?.timesChosen, {DoseSlot.morning});
    });

    test('a load that began before the save is waited for, then a new one runs', () async {
      final container = makeContainer();
      final wait = Completer<MedicinePlan>();
      api.onPlan = () => wait.future;
      final olderLoad = controllerOf(container).load();
      final save = controllerOf(container).saveReminderTimes({DoseSlot.night: '22:00'});
      await Future<void>.delayed(Duration.zero);
      wait.complete(samplePlan());
      api.onPlan = () => samplePlan(timesChosen: {DoseSlot.night});
      await Future.wait([olderLoad, save]);
      expect(api.planCalls, 2);
      expect(container.read(medicinesControllerProvider).plan?.timesChosen, {DoseSlot.night});
    });

    test('a failed save throws, so the screen can say so', () async {
      final container = makeContainer();
      api.timesError = const MedicinesException(MedicinesFailure.network);
      await expectLater(
        controllerOf(container).saveReminderTimes({DoseSlot.morning: '07:00'}),
        throwsA(isA<MedicinesException>().having((e) => e.failure, 'failure', MedicinesFailure.network)),
      );
      expect(api.planCalls, 0);
    });
  });
}
