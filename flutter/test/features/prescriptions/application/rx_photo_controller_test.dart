import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_photo_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakePrescriptionCamera camera;
  late FakeRxApi api;
  late Future<PrescriptionFile> Function(Uint8List bytes) prepare;
  final user = UserProfile.fromJson(userJson());

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(FakeAuthService()),
        prescriptionCameraProvider.overrideWithValue(camera),
        prescriptionPhotoFileProvider.overrideWithValue((bytes) => prepare(bytes)),
        rxApiProvider.overrideWithValue(api),
        rxApprovalStoreProvider.overrideWithValue(MemoryRxApprovalStore()),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    camera = FakePrescriptionCamera();
    api = FakeRxApi(approved: false);
    prepare = instantPhotoFile;
  });

  test('a photo is shown for checking; nothing is sent until "Send"', () async {
    camera.next = cameraJpeg();
    final c = container();
    await c.read(rxPhotoControllerProvider.notifier).takePhoto();
    final state = c.read(rxPhotoControllerProvider);
    expect(state.step, RxPhotoStep.preview);
    expect(state.photo, isNotNull);
    expect(api.uploads, isEmpty);
  });

  test('"opening" while the camera is open; closing it without a photo changes nothing', () async {
    camera.pending = Completer<Uint8List?>();
    final c = container();
    final taking = c.read(rxPhotoControllerProvider.notifier).takePhoto();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.opening);
    camera.pending!.complete(null);
    await taking;
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.idle);
  });

  test('taking again from the preview and closing the camera keeps the first photo', () async {
    camera.next = cameraJpeg();
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    final first = c.read(rxPhotoControllerProvider).photo;
    camera.next = null;
    await photos.takePhoto();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.preview);
    expect(c.read(rxPhotoControllerProvider).photo, same(first));
  });

  test('send: uploaded, then the status is checked again', () async {
    camera.next = cameraJpeg();
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    await photos.send();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.sent);
    expect(c.read(rxPhotoControllerProvider).photo, isNull, reason: 'the photo leaves the phone memory');
    expect(api.uploads, hasLength(1));
    await pumpEventQueue();
    expect(api.statusCalls, 1);
    expect(c.read(rxStatusControllerProvider).locked, isTrue);
  });

  test('"sending" while it goes; a second tap does not send twice', () async {
    camera.next = cameraJpeg();
    api.pendingUpload = Completer<void>();
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    final sending = photos.send();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.sending);
    await photos.send();
    api.pendingUpload!.complete();
    await sending;
    expect(api.uploads, hasLength(1));
  });

  test('not clear: retake with the problems, and the photo is dropped', () async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => const RxRetake([RxPhotoProblem.blurred, RxPhotoProblem.tooDark]);
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    await photos.send();
    final state = c.read(rxPhotoControllerProvider);
    expect(state.step, RxPhotoStep.retake);
    expect(state.problems, [RxPhotoProblem.blurred, RxPhotoProblem.tooDark]);
    expect(state.photo, isNull);
  });

  test('no connection: the photo stays, with the reason, to send again', () async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => throw const RxApiException(RxFailure.network);
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    await photos.send();
    var state = c.read(rxPhotoControllerProvider);
    expect(state.step, RxPhotoStep.preview);
    expect(state.failure, RxFailure.network);
    expect(state.photo, isNotNull);

    api.onUpload = (_) => const RxUploaded(9);
    await photos.send();
    state = c.read(rxPhotoControllerProvider);
    expect(state.step, RxPhotoStep.sent);
    expect(api.uploads, hasLength(2));
  });

  test('too many photos today: failed, photo dropped', () async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => throw const RxApiException(RxFailure.tooManyToday, status: 429);
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    await photos.send();
    final state = c.read(rxPhotoControllerProvider);
    expect(state.step, RxPhotoStep.failed);
    expect(state.failure, RxFailure.tooManyToday);
    expect(state.photo, isNull);
  });

  test('camera problems', () async {
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    camera.next = const PrescriptionCameraException(CameraFailureKind.unavailable);
    await photos.takePhoto();
    expect(c.read(rxPhotoControllerProvider).failure, RxFailure.cameraUnavailable);
    camera.next = const PrescriptionCameraException(CameraFailureKind.other);
    await photos.takePhoto();
    expect(c.read(rxPhotoControllerProvider).failure, RxFailure.photoFailed);
    camera.next = cameraJpeg();
    prepare = (_) async => throw const PrescriptionPhotoException('CAMERA_IMAGE_TOO_LARGE');
    await photos.takePhoto();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.failed);
    expect(c.read(rxPhotoControllerProvider).failure, RxFailure.tooLarge);
  });

  test('a photo lost when Android closed the app comes back for checking', () async {
    camera.lost = cameraJpeg();
    final c = container();
    expect(await c.read(rxPhotoControllerProvider.notifier).restoreLostPhoto(), isTrue);
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.preview);

    camera.lost = null;
    final empty = container();
    expect(await empty.read(rxPhotoControllerProvider.notifier).restoreLostPhoto(), isFalse);
    expect(empty.read(rxPhotoControllerProvider).step, RxPhotoStep.idle);
  });

  test('reset drops the photo, but not while it is being sent', () async {
    camera.next = cameraJpeg();
    final c = container();
    final photos = c.read(rxPhotoControllerProvider.notifier);
    await photos.takePhoto();
    photos.reset();
    expect(c.read(rxPhotoControllerProvider).step, RxPhotoStep.idle);
  });
}
