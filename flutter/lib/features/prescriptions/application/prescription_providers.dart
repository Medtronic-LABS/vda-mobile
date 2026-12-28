import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_photo_file.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_camera.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

final prescriptionCameraProvider = Provider<PrescriptionCamera>((ref) => PrescriptionCamera());

/// Turns a camera photo into the upload ([prescriptionPhotoFile], in a background isolate). Widget tests replace it,
/// because a background isolate does not finish inside a widget test's fake clock.
final prescriptionPhotoFileProvider = Provider<Future<PrescriptionFile> Function(Uint8List photo)>(
  (ref) => prescriptionPhotoFile,
);
