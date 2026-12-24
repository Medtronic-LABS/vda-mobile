import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_camera.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// The camera step of the chat, copied from the PWA (VdaTab.tsx:453-455, 495-555).
class PrescriptionPhotoState {
  const PrescriptionPhotoState({this.opening = false, this.photo, this.uploading = false, this.error});

  /// The camera is opening or the photo is being prepared: "कैमरा खुल रहा है…" (PWA `cameraBusy`).
  final bool opening;

  /// The photo shown in the review screen; nothing is sent until the patient confirms (PWA `cameraPhoto`).
  final PrescriptionFile? photo;

  /// "पर्ची अपलोड हो रही है…" after Confirm & Upload (PWA `cameraUploading`).
  final bool uploading;

  /// The red line under the input deck, in the language of the moment it happened (PWA `attachmentError`).
  final String? error;

  PrescriptionPhotoState copyWith({
    bool? opening,
    PrescriptionFile? Function()? photo,
    bool? uploading,
    String? Function()? error,
  }) => PrescriptionPhotoState(
    opening: opening ?? this.opening,
    photo: photo != null ? photo() : this.photo,
    uploading: uploading ?? this.uploading,
    error: error != null ? error() : this.error,
  );
}

final prescriptionPhotoControllerProvider = NotifierProvider<PrescriptionPhotoController, PrescriptionPhotoState>(
  PrescriptionPhotoController.new,
);

/// Takes a prescription photo, shows it for review, and sends it only after "पुष्टि करें और अपलोड करें".
class PrescriptionPhotoController extends Notifier<PrescriptionPhotoState> {
  @override
  PrescriptionPhotoState build() => const PrescriptionPhotoState();

  PrescriptionCamera get _camera => ref.read(prescriptionCameraProvider);

  /// "फोटो खींचें" and "फिर फोटो लें" (VdaTab.tsx:511-530). Closing the camera without a photo is not an error.
  /// A photo that cannot be prepared shows the same "try again" line as a camera failure, as in the PWA.
  Future<void> takePhoto({required String lang}) async {
    if (state.opening || state.uploading) return;
    state = state.copyWith(opening: true, error: () => null);
    try {
      final photo = await _camera.takePhoto();
      if (photo != null) await _prepare(photo);
    } on PrescriptionCameraException catch (failure) {
      state = state.copyWith(
        error: () => failure.kind == CameraFailureKind.unavailable ? _cameraUnavailable(lang) : _photoFailed(lang),
      );
    } catch (_) {
      state = state.copyWith(error: () => _photoFailed(lang));
    } finally {
      state = state.copyWith(opening: false);
    }
  }

  /// Android may close the app while its camera is open. When the chat opens again, the photo taken comes back
  /// for review (VdaTab.tsx:533-544). Anything that brings back no photo (a camera error, no camera plugin) is
  /// ignored, as the PWA ignores a restored result without data; only a photo that cannot be prepared shows a line.
  Future<void> restoreLostPhoto({required String lang}) async {
    final Uint8List? photo;
    try {
      photo = await _camera.retrieveLostPhoto();
    } catch (_) {
      return;
    }
    if (photo == null) return;
    try {
      await _prepare(photo);
    } catch (_) {
      state = state.copyWith(error: () => _restoreFailed(lang));
    }
  }

  /// VdaTab.tsx:502-509: the new photo replaces any earlier one and clears the red line. The chat input deck
  /// clears a chosen file when it sees the new photo.
  Future<void> _prepare(Uint8List photo) async {
    final file = await ref.read(prescriptionPhotoFileProvider)(photo);
    // PARITY TODO (reports, switched off): clear the active report here (VdaTab.tsx:504).
    state = state.copyWith(photo: () => file, error: () => null);
  }

  /// "रद्द करें" in the review screen (VdaTab.tsx:495-500, 932).
  void cancel() {
    if (state.uploading) return;
    state = state.copyWith(photo: () => null);
  }

  /// The X on the red line (VdaTab.tsx:1017-1019).
  void clearError() => state = state.copyWith(error: () => null);

  /// "पुष्टि करें और अपलोड करें" (VdaTab.tsx:546-555): send the photo as "[Prescription Attachment: <name>]",
  /// then close the review. Nothing happens while an answer is being prepared ([chatBusy]), and the review stays
  /// open if sending fails, so the patient can try again.
  Future<void> confirm(Future<void> Function(PrescriptionFile file, String text) send, {required bool chatBusy}) async {
    final photo = state.photo;
    if (photo == null || state.uploading || chatBusy) return;
    state = state.copyWith(uploading: true);
    try {
      await send(photo, '[Prescription Attachment: ${photo.name}]');
      state = state.copyWith(photo: () => null);
    } finally {
      state = state.copyWith(uploading: false);
    }
  }

  static String _cameraUnavailable(String lang) => lang == 'hi'
      ? 'कैमरा उपलब्ध नहीं है। फोन की कैमरा अनुमति जाँचें।'
      : 'Camera is unavailable. Check camera access on your phone.';

  static String _photoFailed(String lang) =>
      lang == 'hi' ? 'फोटो नहीं ली जा सकी। फिर कोशिश करें।' : 'Could not take a photo. Please try again.';

  static String _restoreFailed(String lang) =>
      lang == 'hi' ? 'फोटो वापस नहीं खोली जा सकी। फिर फोटो लें।' : 'Could not restore the photo. Please retake it.';
}
