import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_photo_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../../../helpers/test_fakes.dart';

// The camera step of the chat (PWA VdaTab.tsx:495-555). Photos go through the real re-encoding here.
void main() {
  late FakePrescriptionCamera camera;
  late ProviderContainer container;
  late List<(PrescriptionFile, String)> sent;

  PrescriptionPhotoController photos() => container.read(prescriptionPhotoControllerProvider.notifier);
  PrescriptionPhotoState state() => container.read(prescriptionPhotoControllerProvider);
  Future<void> send(PrescriptionFile file, String text) async => sent.add((file, text));

  setUp(() {
    camera = FakePrescriptionCamera();
    sent = [];
    container = ProviderContainer(overrides: [prescriptionCameraProvider.overrideWithValue(camera)]);
    addTearDown(container.dispose);
  });

  test('a photo opens the review and is sent only after confirm, as "[Prescription Attachment: <name>]"', () async {
    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');

    final photo = state().photo!;
    expect(photo.name, matches(RegExp(r'^prescription-\d+\.jpg$')));
    expect(photo.mimeType, 'image/jpeg');
    expect(state().opening, isFalse);
    expect(sent, isEmpty);

    await photos().confirm(send, chatBusy: false);
    expect(sent.single.$1, same(photo));
    expect(sent.single.$2, '[Prescription Attachment: ${photo.name}]');
    expect(state().photo, isNull);
    expect(state().uploading, isFalse);
  });

  test('closing the camera without a photo shows no error (Capacitor OS-PLUG-CAMR-0006)', () async {
    camera.next = null;
    await photos().takePhoto(lang: 'hi');
    expect(state().photo, isNull);
    expect(state().error, isNull);
    expect(state().opening, isFalse);
  });

  test('no camera, or camera access refused, asks to check the camera permission (OS-PLUG-CAMR-0003)', () async {
    camera.next = const PrescriptionCameraException(CameraFailureKind.unavailable);
    await photos().takePhoto(lang: 'hi');
    expect(state().error, 'कैमरा उपलब्ध नहीं है। फोन की कैमरा अनुमति जाँचें।');

    await photos().takePhoto(lang: 'en');
    expect(state().error, 'Camera is unavailable. Check camera access on your phone.');
  });

  test('any other camera failure says to try again', () async {
    camera.next = const PrescriptionCameraException(CameraFailureKind.other);
    await photos().takePhoto(lang: 'hi');
    expect(state().error, 'फोटो नहीं ली जा सकी। फिर कोशिश करें।');
    expect(state().opening, isFalse);
  });

  test('a photo that cannot be read says to try again, as the PWA does for CAMERA_IMAGE_UNAVAILABLE', () async {
    camera.next = Uint8List.fromList([1, 2, 3]);
    await photos().takePhoto(lang: 'en');
    expect(state().error, 'Could not take a photo. Please try again.');
    expect(state().photo, isNull);
  });

  test('while the camera is opening, a second tap is ignored', () async {
    final wait = Completer<Uint8List?>();
    camera.pending = wait;
    final first = photos().takePhoto(lang: 'hi');
    expect(state().opening, isTrue);

    await photos().takePhoto(lang: 'hi');
    expect(camera.takeCalls, 1);

    wait.complete(null);
    await first;
    expect(state().opening, isFalse);
  });

  test('a new attempt clears the earlier error, and a new photo replaces the earlier one', () async {
    camera.next = const PrescriptionCameraException(CameraFailureKind.other);
    await photos().takePhoto(lang: 'hi');
    expect(state().error, isNotNull);

    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');
    final first = state().photo;
    expect(state().error, isNull);

    camera.next = cameraJpeg(width: 50);
    await photos().takePhoto(lang: 'hi'); // "फिर फोटो लें"
    expect(state().photo, isNot(same(first)));
  });

  test('confirm waits while an answer is being prepared', () async {
    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');
    await photos().confirm(send, chatBusy: true);
    expect(sent, isEmpty);
    expect(state().photo, isNotNull);
  });

  test('if sending fails, the photo stays in review for another try', () async {
    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');
    await expectLater(photos().confirm((_, _) async => throw StateError('offline'), chatBusy: false), throwsStateError);
    expect(state().photo, isNotNull);
    expect(state().uploading, isFalse);
  });

  test('while uploading, cancel and a second confirm are ignored', () async {
    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');
    final upload = Completer<void>();
    final confirming = photos().confirm((file, text) => upload.future, chatBusy: false);
    expect(state().uploading, isTrue);

    photos().cancel();
    await photos().confirm(send, chatBusy: false);
    expect(state().photo, isNotNull);
    expect(sent, isEmpty);

    upload.complete();
    await confirming;
    expect(state().photo, isNull);
  });

  test('cancel discards the photo without sending it', () async {
    camera.next = cameraJpeg();
    await photos().takePhoto(lang: 'hi');
    photos().cancel();
    expect(state().photo, isNull);
    expect(sent, isEmpty);
  });

  test('the X on the red line clears it', () async {
    camera.next = const PrescriptionCameraException(CameraFailureKind.other);
    await photos().takePhoto(lang: 'hi');
    photos().clearError();
    expect(state().error, isNull);
  });

  group('photo taken just before Android closed the app (VdaTab.tsx:533-544)', () {
    test('comes back for review', () async {
      camera.lost = cameraJpeg();
      await photos().restoreLostPhoto(lang: 'hi');
      expect(state().photo, isNotNull);
      expect(state().error, isNull);
    });

    test('nothing to bring back changes nothing', () async {
      camera.lost = null;
      await photos().restoreLostPhoto(lang: 'hi');
      expect(state().photo, isNull);
      expect(state().error, isNull);
    });

    test('a camera error is ignored, as the PWA ignores a restored result without data', () async {
      camera.lost = const PrescriptionCameraException(CameraFailureKind.other);
      await photos().restoreLostPhoto(lang: 'hi');
      expect(state().photo, isNull);
      expect(state().error, isNull);
    });

    test('a photo that cannot be read asks the patient to retake it', () async {
      camera.lost = Uint8List.fromList([9, 9, 9]);
      await photos().restoreLostPhoto(lang: 'hi');
      expect(state().error, 'फोटो वापस नहीं खोली जा सकी। फिर फोटो लें।');

      await photos().restoreLostPhoto(lang: 'en');
      expect(state().error, 'Could not restore the photo. Please retake it.');
    });
  });
}
