import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_camera.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// Where the prescription photo is: nothing yet, the camera opening, shown for checking, being sent, or answered.
enum RxPhotoStep { idle, opening, preview, sending, sent, retake, failed }

class RxCaptureState {
  const RxCaptureState({this.step = RxPhotoStep.idle, this.photo, this.problems = const [], this.failure});

  final RxPhotoStep step;

  /// The photo to check and send (preview, sending, and preview after a failed send). Kept only in memory.
  final PrescriptionFile? photo;

  /// Why the server asked for a new photo ([RxPhotoStep.retake]).
  final List<RxPhotoProblem> problems;

  /// What went wrong ([RxPhotoStep.failed], or [RxPhotoStep.preview] after a send that can be tried again).
  final RxFailure? failure;

  bool get busy => step == RxPhotoStep.opening || step == RxPhotoStep.sending;
}

final rxPhotoControllerProvider = NotifierProvider<RxPhotoController, RxCaptureState>(RxPhotoController.new);

/// Takes the prescription photo with the phone's camera, shows it, and sends it only when the patient taps Send.
/// The photo is shrunk and stripped of its tags (location included) before it leaves the phone
/// ([prescriptionPhotoFileProvider]).
class RxPhotoController extends Notifier<RxCaptureState> {
  int _generation = 0;

  @override
  RxCaptureState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    return const RxCaptureState();
  }

  PrescriptionCamera get _camera => ref.read(prescriptionCameraProvider);

  /// "Take photo" and "Take again". Closing the camera without a photo changes nothing.
  Future<void> takePhoto() async {
    if (state.busy) return;
    final before = state;
    final generation = _generation;
    state = const RxCaptureState(step: RxPhotoStep.opening);
    try {
      final bytes = await _camera.takePhoto();
      if (generation != _generation) return;
      if (bytes == null) {
        state = before;
        return;
      }
      await _prepare(bytes, generation);
    } on PrescriptionCameraException catch (failure) {
      _fail(
        failure.kind == CameraFailureKind.unavailable ? RxFailure.cameraUnavailable : RxFailure.photoFailed,
        generation,
      );
    } on PrescriptionPhotoException catch (failure) {
      _fail(failure.code == 'CAMERA_IMAGE_TOO_LARGE' ? RxFailure.tooLarge : RxFailure.photoFailed, generation);
    } catch (_) {
      _fail(RxFailure.photoFailed, generation);
    }
  }

  /// Android may close the app while its camera is open; when the app starts again the photo comes back here.
  /// True when there is something to show (the photo, or why it could not be used).
  Future<bool> restoreLostPhoto() async {
    final generation = _generation;
    final Uint8List? bytes;
    try {
      bytes = await _camera.retrieveLostPhoto();
    } catch (_) {
      return false;
    }
    if (bytes == null || generation != _generation) return false;
    try {
      await _prepare(bytes, generation);
    } catch (_) {
      _fail(RxFailure.photoFailed, generation);
    }
    return true;
  }

  Future<void> _prepare(Uint8List bytes, int generation) async {
    final file = await ref.read(prescriptionPhotoFileProvider)(bytes);
    if (generation == _generation) state = RxCaptureState(step: RxPhotoStep.preview, photo: file);
  }

  void _fail(RxFailure failure, int generation) {
    if (generation == _generation) state = RxCaptureState(step: RxPhotoStep.failed, failure: failure);
  }

  /// "Send". After a send that can be tried again (no connection, server down, login) the photo stays on screen.
  Future<void> send() async {
    final photo = state.photo;
    if (photo == null || state.busy) return;
    final generation = _generation;
    state = RxCaptureState(step: RxPhotoStep.sending, photo: photo);
    try {
      final result = await ref.read(rxApiProvider).upload(photo);
      if (generation != _generation) return;
      switch (result) {
        case RxUploaded():
          state = const RxCaptureState(step: RxPhotoStep.sent);
          unawaited(ref.read(rxStatusControllerProvider.notifier).refreshAfterUpload());
        case RxRetake(:final problems):
          state = RxCaptureState(step: RxPhotoStep.retake, problems: problems);
      }
    } on RxApiException catch (error) {
      if (generation != _generation) return;
      final again = switch (error.failure) {
        RxFailure.network || RxFailure.unavailable || RxFailure.signIn => true,
        _ => false,
      };
      state = again
          ? RxCaptureState(step: RxPhotoStep.preview, photo: photo, failure: error.failure)
          : RxCaptureState(step: RxPhotoStep.failed, failure: error.failure);
    } catch (_) {
      if (generation == _generation) {
        state = RxCaptureState(step: RxPhotoStep.preview, photo: photo, failure: RxFailure.unavailable);
      }
    }
  }

  /// Back to the start (leaving the screen, or dropping the photo shown).
  void reset() {
    if (state.step == RxPhotoStep.sending) return;
    state = const RxCaptureState();
  }
}
