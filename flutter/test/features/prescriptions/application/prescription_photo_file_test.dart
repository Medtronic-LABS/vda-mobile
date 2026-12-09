import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sehat_saathi/features/prescriptions/application/prescription_photo_file.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../../../helpers/test_fakes.dart';

/// A camera JPEG carrying the tags a phone writes: camera make, a GPS tag and its rotation.
Uint8List phonePhoto(int width, int height, {int orientation = 1}) {
  final photo = img.Image(width: width, height: height);
  photo.exif.imageIfd.make = 'PhoneCam';
  photo.exif.imageIfd.orientation = orientation;
  photo.exif.gpsIfd[0x0001] = img.IfdValueAscii('N'); // GPSLatitudeRef
  return img.encodeJpg(photo);
}

/// Random pixels, so the JPEG quality changes the file size.
Uint8List noisyPhoto() {
  final random = Random(7);
  final photo = img.Image(width: 160, height: 160);
  for (final pixel in photo) {
    pixel.setRgb(random.nextInt(256), random.nextInt(256), random.nextInt(256));
  }
  return img.encodeJpg(photo);
}

Matcher photoError(String code) => throwsA(isA<PrescriptionPhotoException>().having((e) => e.code, 'code', code));

void main() {
  // Ported from vda-mobile src/services/__tests__/prescription-camera.test.ts:7-26. The page is 4400 x 600 instead of
  // 4400 x 6000 to keep the test fast; the same rule (fit inside 2200 x 3000) halves it.
  test('resizes a captured page and uploads a JPEG without source metadata', () async {
    final original = phonePhoto(4400, 600);
    expect(img.decodeJpg(original)!.exif.isEmpty, isFalse);

    final file = await prescriptionPhotoFile(original, now: DateTime.fromMillisecondsSinceEpoch(1700000000000));

    expect(file.mimeType, 'image/jpeg');
    expect(file.name, 'prescription-1700000000000.jpg');
    final uploaded = img.decodeJpg(file.bytes)!;
    expect((uploaded.width, uploaded.height), (2200, 300));
    expect(uploaded.exif.isEmpty, isTrue); // no GPS, camera make or rotation tag
  });

  test('the file name uses the time the photo was taken', () async {
    final file = await prescriptionPhotoFile(cameraJpeg());
    expect(file.name, matches(RegExp(r'^prescription-\d+\.jpg$')));
  });

  test('a sideways photo is turned upright before its rotation tag is dropped', () {
    // Rotation tag 6 = "turn 90 degrees clockwise to view", as Android cameras write for a portrait photo.
    final uploaded = img.decodeJpg(reencodePrescriptionPhoto(phonePhoto(30, 20, orientation: 6)))!;
    expect((uploaded.width, uploaded.height), (20, 30));
    expect(uploaded.exif.isEmpty, isTrue);
  });

  test('a page that already fits is never enlarged', () {
    final uploaded = img.decodeJpg(reencodePrescriptionPhoto(cameraJpeg(width: 100, height: 50)))!;
    expect((uploaded.width, uploaded.height), (100, 50));
  });

  test('a tall page is fitted to 3000 px high', () {
    final uploaded = img.decodeJpg(reencodePrescriptionPhoto(cameraJpeg(width: 300, height: 6000)))!;
    expect((uploaded.width, uploaded.height), (150, 3000));
  });

  test('uses quality 76 when quality 88 is over the 9 MB mark', () {
    final photo = noisyPhoto();
    final normal = reencodePrescriptionPhoto(photo);
    final smaller = reencodePrescriptionPhoto(photo, retryAboveBytes: normal.length - 1);
    expect(smaller.length, lessThan(normal.length));
  });

  test('refuses a photo that is still over 10 MB', () {
    expect(() => reencodePrescriptionPhoto(noisyPhoto(), maxBytes: 100), photoError('CAMERA_IMAGE_TOO_LARGE'));
  });

  test('refuses bytes that are not a photo', () {
    expect(() => reencodePrescriptionPhoto(Uint8List.fromList([1, 2, 3, 4])), photoError('CAMERA_IMAGE_UNAVAILABLE'));
  });
}
