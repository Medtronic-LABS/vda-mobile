import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// The largest page the upload keeps, and the JPEG qualities, from prescription-camera.service.ts:10-21.
const _maxWidth = 2200;
const _maxHeight = 3000;
const _quality = 88;
const _retryQuality = 76;

/// Turns a camera photo into the JPEG that is uploaded, as the PWA's `prescriptionCameraFile` does
/// (prescription-camera.service.ts:4-26): the file is named `prescription-<timestamp>.jpg`.
///
/// The pixel work runs in a background isolate, so the screen does not freeze on a budget phone.
/// Throws [PrescriptionPhotoException] when the photo cannot be used.
Future<PrescriptionFile> prescriptionPhotoFile(Uint8List photo, {DateTime? now}) async {
  final jpeg = await compute(reencodePrescriptionPhoto, photo);
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return PrescriptionFile(bytes: jpeg, name: 'prescription-$stamp.jpg', mimeType: 'image/jpeg');
}

/// The pixel work of [prescriptionPhotoFile] (prescription-camera.service.ts:8-21):
/// - fit the page inside 2200×3000, never enlarging it;
/// - encode as JPEG quality 88, or 76 when that is over [retryAboveBytes] (9 MB);
/// - refuse with `CAMERA_IMAGE_TOO_LARGE` when it is still over [maxBytes] (10 MB);
/// - refuse with `CAMERA_IMAGE_UNAVAILABLE` when the photo cannot be read.
///
/// Re-encoding removes every metadata tag, including GPS. The PWA gets this from its canvas; here it matters
/// even more, because the Android camera plugin copies the original photo's tags into the resized one.
/// The phone's rotation tag is applied to the pixels first, so the page stays upright without it.
@visibleForTesting
Uint8List reencodePrescriptionPhoto(
  Uint8List photo, {
  int retryAboveBytes = 9 * 1024 * 1024,
  int maxBytes = 10 * 1024 * 1024,
}) {
  final decoded = img.decodeImage(photo);
  if (decoded == null) throw const PrescriptionPhotoException('CAMERA_IMAGE_UNAVAILABLE');
  final upright = img.bakeOrientation(decoded);

  final scale = math.min(1.0, math.min(_maxWidth / upright.width, _maxHeight / upright.height));
  final page = scale < 1
      ? img.copyResize(
          upright,
          width: math.max(1, (upright.width * scale).round()),
          height: math.max(1, (upright.height * scale).round()),
          interpolation: img.Interpolation.linear,
        )
      : upright;
  page.exif = img.ExifData();

  Uint8List encode(int quality) => img.encodeJpg(page, quality: quality, chroma: img.JpegChroma.yuv420);
  var jpeg = encode(_quality);
  if (jpeg.length > retryAboveBytes) jpeg = encode(_retryQuality);
  if (jpeg.length > maxBytes) throw const PrescriptionPhotoException('CAMERA_IMAGE_TOO_LARGE');
  return jpeg;
}
