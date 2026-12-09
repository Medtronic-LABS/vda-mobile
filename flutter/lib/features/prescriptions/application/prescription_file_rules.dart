import 'package:sehat_saathi/features/prescriptions/domain/prescription_file_types.dart';

// The patient-facing checks for a chosen prescription file (VdaTab.tsx:459-483).

/// The red error for a file that cannot be sent, or null when it is fine.
String? prescriptionFileError({required String mimeType, required int size, required String lang}) {
  final hi = lang == 'hi';
  if (!allowedPrescriptionMimeTypes.contains(mimeType.toLowerCase())) {
    return hi
        ? 'केवल PDF, JPG या PNG पर्ची अपलोड कर सकते हैं।'
        : 'Please select a PDF, JPG, or PNG prescription document.';
  }
  if (size > prescriptionMaxBytes) {
    return hi ? 'फाइल का साइज़ 10MB से कम होना चाहिए।' : 'File size must be under 10MB.';
  }
  return null;
}

/// "123.4 KB • JPEG": the file strip's size line (VdaTab.tsx:999-1001).
String prescriptionFileSizeLine(int size, String mimeType) {
  final subtype = mimeType.contains('/') ? mimeType.split('/')[1].toUpperCase() : '';
  return '${(size / 1024).toStringAsFixed(1)} KB • $subtype';
}
