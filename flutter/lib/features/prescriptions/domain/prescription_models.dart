import 'dart:typed_data';

// The prescription photo on its way to the reader, and why the camera could not give one.

/// A photo the patient took, ready to upload (shrunk, with its tags removed).
class PrescriptionFile {
  const PrescriptionFile({required this.bytes, required this.name, required this.mimeType});

  final Uint8List bytes;
  final String name;

  /// For example `image/jpeg`.
  final String mimeType;

  int get size => bytes.length;
}

/// Why the camera gave no photo (VdaTab.tsx:521-527). Closing the camera without a photo is not a failure.
enum CameraFailureKind {
  /// No camera, or camera access was refused (Capacitor code `OS-PLUG-CAMR-0003`).
  unavailable,

  /// Anything else.
  other,
}

/// Thrown when the camera cannot be used.
class PrescriptionCameraException implements Exception {
  const PrescriptionCameraException(this.kind);

  final CameraFailureKind kind;

  @override
  String toString() => 'PrescriptionCameraException(${kind.name})';
}

/// Thrown when a camera photo cannot be turned into an upload: `CAMERA_IMAGE_UNAVAILABLE` (unreadable) or
/// `CAMERA_IMAGE_TOO_LARGE` (still over 10 MB) (prescription-camera.service.ts:5-21).
class PrescriptionPhotoException implements Exception {
  const PrescriptionPhotoException(this.code);

  final String code;

  @override
  String toString() => 'PrescriptionPhotoException($code)';
}
