import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_api.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_file_picker.dart';

final prescriptionApiProvider = Provider<PrescriptionApi>((ref) => PrescriptionApi(ref.watch(apiClientProvider)));

final prescriptionFilePickerProvider = Provider<PrescriptionFilePicker>((ref) => const PrescriptionFilePicker());
