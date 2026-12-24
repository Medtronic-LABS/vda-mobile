import 'package:file_picker/file_picker.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_file_types.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// Opens the system file chooser for one prescription file: the PWA's hidden
/// `<input type="file" accept="image/jpeg,image/png,image/webp,application/pdf">` (VdaTab.tsx:1027-1033).
/// On Android it opens the document picker, never the camera, as in the PWA.
class PrescriptionFilePicker {
  const PrescriptionFilePicker();

  /// Null when the patient cancels.
  Future<PickedPrescription?> pick() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: prescriptionPickerExtensions);
    if (file == null) return null;
    final reported = file.xFile.mimeType;
    return PickedPrescription(
      name: file.name,
      mimeType: reported != null && reported.isNotEmpty ? reported : mimeTypeForExtension(file.extension),
      size: file.lengthSync() ?? await file.length() ?? 0,
      readBytes: file.readAsBytes,
    );
  }
}
