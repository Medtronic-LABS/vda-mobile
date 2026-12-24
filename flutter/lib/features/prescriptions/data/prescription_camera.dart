import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// Opens the phone's own camera app for one prescription photo, like the PWA's
/// `Camera.takePhoto({quality: 88, targetWidth: 2200, targetHeight: 3000, correctOrientation: true,
/// saveToGallery: false})` (VdaTab.tsx:516-519). The photo is not saved to the gallery.
/// In a laptop browser this opens a file chooser instead, as the PWA does there.
class PrescriptionCamera {
  PrescriptionCamera({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// The photo's bytes, or null when the patient closes the camera without taking one (Capacitor code
  /// `OS-PLUG-CAMR-0006`, which shows no error). Throws [PrescriptionCameraException] when the camera cannot be used.
  Future<Uint8List?> takePhoto() async {
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
        maxWidth: 2200,
        maxHeight: 3000,
        requestFullMetadata: false,
      );
      return photo == null ? null : await photo.readAsBytes();
    } on PlatformException catch (error) {
      throw PrescriptionCameraException(
        _unavailableCodes.contains(error.code) ? CameraFailureKind.unavailable : CameraFailureKind.other,
      );
    }
  }

  /// Android may close the app while its camera is open. When the app starts again, this returns the photo that
  /// was taken, like Capacitor's `appRestoredResult` (VdaTab.tsx:533-544). Null when nothing was lost, and always
  /// null off Android.
  Future<Uint8List?> retrieveLostPhoto() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final lost = await _picker.retrieveLostData();
    if (lost.isEmpty) return null;
    if (lost.exception != null) throw const PrescriptionCameraException(CameraFailureKind.other);
    return lost.file?.readAsBytes();
  }

  /// image_picker's codes for "no camera" and "camera access refused" (Android and iOS).
  static const _unavailableCodes = {'no_available_camera', 'camera_access_denied'};
}
