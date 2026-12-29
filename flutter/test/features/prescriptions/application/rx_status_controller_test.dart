import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeRxApi api;
  late MemoryRxApprovalStore approvals;
  final user = UserProfile.fromJson(userJson());

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(FakeAuthService()),
        rxApiProvider.overrideWithValue(api),
        rxApprovalStoreProvider.overrideWithValue(approvals),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    api = FakeRxApi(approved: false);
    approvals = MemoryRxApprovalStore();
  });

  test('starts locked, with nothing known', () {
    final state = container().read(rxStatusControllerProvider);
    expect(state.locked, isTrue);
    expect(state.approved, isNull);
    expect(state.photos, isEmpty);
  });

  test('a new patient stays locked; the photos are shown', () async {
    api.onStatus = () => const RxStatus(approved: false, photos: [RxRecentPhoto(state: RxPhotoState.received)]);
    final c = container();
    await c.read(rxStatusControllerProvider.notifier).start();
    final state = c.read(rxStatusControllerProvider);
    expect(state.locked, isTrue);
    expect(state.latest!.state, RxPhotoState.received);
    expect(approvals.approved, isEmpty);
  });

  test('approval unlocks and is remembered on the phone', () async {
    api.onStatus = () => const RxStatus(approved: true, photos: []);
    final c = container();
    await c.read(rxStatusControllerProvider.notifier).start();
    expect(c.read(rxStatusControllerProvider).locked, isFalse);
    expect(approvals.approved, {user.id});
  });

  test('a remembered approval unlocks before the server answers, and survives a failed check', () async {
    approvals.approved.add(user.id);
    api.onStatus = () => throw const RxApiException(RxFailure.network);
    final c = container();
    await c.read(rxStatusControllerProvider.notifier).start();
    final state = c.read(rxStatusControllerProvider);
    expect(state.locked, isFalse);
    expect(state.failure, RxFailure.network);
    expect(state.loading, isFalse);
  });

  test('silence about approval keeps the patient unlocked; only an explicit "false" locks again', () async {
    approvals.approved.add(user.id);
    api.onStatus = () => const RxStatus(approved: null, photos: []);
    final c = container();
    final controller = c.read(rxStatusControllerProvider.notifier);
    await controller.start();
    expect(c.read(rxStatusControllerProvider).locked, isFalse);

    api.onStatus = () => const RxStatus(approved: false, photos: []);
    await controller.refresh();
    expect(c.read(rxStatusControllerProvider).locked, isTrue);
    expect(approvals.approved, isEmpty);
  });

  test('a failed check keeps the photos and says why; the next one clears it', () async {
    api.onStatus = () => const RxStatus(approved: false, photos: [RxRecentPhoto(state: RxPhotoState.sendClearer)]);
    final c = container();
    final controller = c.read(rxStatusControllerProvider.notifier);
    await controller.refresh();

    api.onStatus = () => throw const RxApiException(RxFailure.unavailable, status: 503);
    await controller.refresh();
    var state = c.read(rxStatusControllerProvider);
    expect(state.failure, RxFailure.unavailable);
    expect(state.latest!.state, RxPhotoState.sendClearer);

    api.onStatus = () => const RxStatus(approved: false, photos: []);
    await controller.refresh();
    state = c.read(rxStatusControllerProvider);
    expect(state.failure, isNull);
  });

  test('one check at a time', () async {
    final c = container();
    final controller = c.read(rxStatusControllerProvider.notifier);
    await Future.wait([controller.refresh(), controller.refresh()]);
    expect(api.statusCalls, 1);
  });

  test('a caller that asks while a check runs waits for that same check', () async {
    final wait = Completer<RxStatus>();
    api.onStatus = () => wait.future;
    final c = container();
    final controller = c.read(rxStatusControllerProvider.notifier);
    final first = controller.refresh();
    var secondDone = false;
    final second = controller.refresh().then((_) => secondDone = true);
    await Future<void>.delayed(Duration.zero);
    expect(secondDone, isFalse);
    wait.complete(const RxStatus(approved: true, photos: []));
    await Future.wait([first, second]);
    expect(api.statusCalls, 1);
    expect(c.read(rxStatusControllerProvider).locked, isFalse);
  });

  test('after a photo is sent, a check that began before it is waited for and a new one runs', () async {
    final wait = Completer<RxStatus>();
    api.onStatus = () => wait.future;
    final c = container();
    final controller = c.read(rxStatusControllerProvider.notifier);
    final olderCheck = controller.refresh();
    final afterUpload = controller.refreshAfterUpload();
    await Future<void>.delayed(Duration.zero);
    wait.complete(const RxStatus(approved: true, photos: []));
    api.onStatus = () => const RxStatus(approved: true, photos: [RxRecentPhoto(id: 9, state: RxPhotoState.received)]);
    await Future.wait([olderCheck, afterUpload]);
    expect(api.statusCalls, 2);
    expect(c.read(rxStatusControllerProvider).latest?.id, 9);
  });

  group('a decision while the app is open (the banner)', () {
    const waiting = RxStatus(approved: true, photos: [RxRecentPhoto(id: 9, state: RxPhotoState.received)]);

    test('a photo waiting at the last check and decided now is the decision', () async {
      api.onStatus = () => waiting;
      final c = container();
      final controller = c.read(rxStatusControllerProvider.notifier);
      await controller.refresh();
      expect(c.read(rxStatusControllerProvider).decided, isNull);

      api.onStatus = () => const RxStatus(
        approved: true,
        photos: [RxRecentPhoto(id: 9, state: RxPhotoState.sendClearer, note: 'Blurred')],
      );
      await controller.refresh();
      final decided = c.read(rxStatusControllerProvider).decided;
      expect(decided?.id, 9);
      expect(decided?.state, RxPhotoState.sendClearer);
      expect(decided?.note, 'Blurred');
    });

    test('a photo already decided at the first check is not a decision of this run', () async {
      api.onStatus = () =>
          const RxStatus(approved: true, photos: [RxRecentPhoto(id: 9, state: RxPhotoState.checked, active: true)]);
      final c = container();
      await c.read(rxStatusControllerProvider.notifier).refresh();
      expect(c.read(rxStatusControllerProvider).decided, isNull);
    });

    test('the decision stays through later checks until dismissed, and does not come back', () async {
      api.onStatus = () => waiting;
      final c = container();
      final controller = c.read(rxStatusControllerProvider.notifier);
      await controller.refresh();
      api.onStatus = () =>
          const RxStatus(approved: true, photos: [RxRecentPhoto(id: 9, state: RxPhotoState.checked, active: true)]);
      await controller.refresh();
      await controller.refresh();
      expect(c.read(rxStatusControllerProvider).decided?.id, 9);

      controller.dismissDecided();
      await controller.refresh();
      expect(c.read(rxStatusControllerProvider).decided, isNull);
    });

    test('a failed check in between keeps the photo waiting, so the decision is still seen', () async {
      api.onStatus = () => waiting;
      final c = container();
      final controller = c.read(rxStatusControllerProvider.notifier);
      await controller.refresh();
      api.onStatus = () => throw const RxApiException(RxFailure.network);
      await controller.refresh();
      api.onStatus = () =>
          const RxStatus(approved: true, photos: [RxRecentPhoto(id: 9, state: RxPhotoState.talkToAnm)]);
      await controller.refresh();
      expect(c.read(rxStatusControllerProvider).decided?.state, RxPhotoState.talkToAnm);
    });
  });
}
