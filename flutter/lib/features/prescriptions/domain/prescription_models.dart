import 'dart:typed_data';

// Prescription data shapes, matching what the PWA reads (vda-mobile/src/services/api.ts:67-84,
// services/medicine-reminder.service.ts:14-37). Every field the backend may leave out is optional.

/// A file the patient picked, before it is checked. Its bytes are read only after the checks pass,
/// so a very large file is never loaded into memory.
class PickedPrescription {
  const PickedPrescription({required this.name, required this.mimeType, required this.size, required this.readBytes});

  final String name;

  /// As the browser or phone reports it; empty when unknown (then the type check rejects it).
  final String mimeType;
  final int size;
  final Future<Uint8List> Function() readBytes;
}

/// A file the patient chose or photographed, ready to upload.
class PrescriptionFile {
  const PrescriptionFile({required this.bytes, required this.name, required this.mimeType});

  final Uint8List bytes;
  final String name;

  /// For example `image/jpeg` or `application/pdf`.
  final String mimeType;

  int get size => bytes.length;
  bool get isImage => mimeType.startsWith('image/');

  /// The type badge in the patient's bubble: the MIME subtype in capitals, `DOCUMENT` when there is none
  /// (App.tsx:925-946). For example `image/jpeg` → `JPEG`, `application/pdf` → `PDF`.
  String get typeLabel {
    final subtype = mimeType.contains('/') ? mimeType.split('/').last : '';
    return subtype.isEmpty ? 'DOCUMENT' : subtype.toUpperCase();
  }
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

/// One medicine on a prescription record. Filled by the backend only after a health worker verifies it.
class PrescriptionMedicine {
  const PrescriptionMedicine({
    this.medicationName,
    this.normalizedName,
    this.strength,
    this.dosage,
    this.dosageForm,
    this.frequency,
    this.timing,
    this.duration,
    this.instructions,
    this.confidence,
  });

  factory PrescriptionMedicine.fromJson(Map<String, dynamic> json) => PrescriptionMedicine(
    medicationName: json['medicationName'] as String?,
    normalizedName: json['normalizedName'] as String?,
    strength: json['strength'] as String?,
    dosage: json['dosage'] as String?,
    dosageForm: json['dosageForm'] as String?,
    frequency: json['frequency'] as String?,
    timing: json['timing'] as String?,
    duration: json['duration'] as String?,
    instructions: json['instructions'] as String?,
    confidence: json['confidence']?.toString(),
  );

  final String? medicationName;
  final String? normalizedName;
  final String? strength;
  final String? dosage;
  final String? dosageForm;
  final String? frequency;
  final String? timing;
  final String? duration;
  final String? instructions;
  final String? confidence;
}

/// A prescription record: the upload reply, and the active plan in the status reply
/// (backend `patientView`, prescription.service.ts:276).
class PrescriptionRecord {
  const PrescriptionRecord({
    required this.id,
    this.prescriptionId,
    this.extractionStatus,
    this.verificationStatus,
    this.activePlan = false,
    this.planRevision,
    this.patientReviewReason,
    this.medications = const [],
    this.createdAt,
    this.updatedAt,
  });

  factory PrescriptionRecord.fromJson(Map<String, dynamic> json) => PrescriptionRecord(
    id: json['id'] as String,
    prescriptionId: json['prescriptionId'] as String?,
    extractionStatus: json['extractionStatus'] as String?,
    verificationStatus: json['verificationStatus'] as String?,
    activePlan: json['activePlan'] == true,
    planRevision: (json['planRevision'] as num?)?.toInt(),
    patientReviewReason: json['patientReviewReason'] as String?,
    medications: [
      for (final item in (json['medications'] as List? ?? const []))
        if (item is Map<String, dynamic>) PrescriptionMedicine.fromJson(item),
    ],
    createdAt: json['createdAt'] as String?,
    updatedAt: json['updatedAt'] as String?,
  );

  /// The database record id. The status check and the context endpoint match on this, not on [prescriptionId]
  /// (medicine-reminder.service.ts:321-323).
  final String id;
  final String? prescriptionId;
  final String? extractionStatus;

  /// `UNVERIFIED`, `PENDING_VERIFICATION`, `VERIFIED`, `REJECTED`, `NEEDS_RESUBMISSION` or `SUPERSEDED`.
  /// The PWA treats a missing value as `UNVERIFIED` (medicine-reminder.service.ts:316).
  final String? verificationStatus;
  final bool activePlan;
  final int? planRevision;
  final String? patientReviewReason;
  final List<PrescriptionMedicine> medications;
  final String? createdAt;
  final String? updatedAt;
}

/// What the AI read from the latest upload, before a health worker checks it.
class ExtractedMedicine {
  const ExtractedMedicine({required this.name, this.strength, this.frequency, this.timing, this.uncertain = false});

  factory ExtractedMedicine.fromJson(Map<String, dynamic> json) => ExtractedMedicine(
    name: json['name'] as String? ?? '',
    strength: json['strength'] as String?,
    frequency: json['frequency'] as String?,
    timing: json['timing'] as String?,
    uncertain: json['uncertain'] == true,
  );

  final String name;
  final String? strength;
  final String? frequency;
  final String? timing;
  final bool uncertain;
}

class ExtractedInvestigation {
  const ExtractedInvestigation({required this.name, this.uncertain = false});

  factory ExtractedInvestigation.fromJson(Map<String, dynamic> json) =>
      ExtractedInvestigation(name: json['name'] as String? ?? '', uncertain: json['uncertain'] == true);

  final String name;
  final bool uncertain;
}

/// The patient's newest submission in the status reply (PWA `PatientPrescriptionLatestSubmission`, api.ts:69-80).
class PrescriptionSubmission {
  const PrescriptionSubmission({
    required this.id,
    required this.extractionStatus,
    required this.verificationStatus,
    this.updatedAt,
    this.activePlan = false,
    this.patientReviewReason,
    this.medications,
    this.investigations,
  });

  factory PrescriptionSubmission.fromJson(Map<String, dynamic> json) {
    final details = json['extractedDetails'];
    final extracted = details is Map<String, dynamic> ? details : null;
    return PrescriptionSubmission(
      id: json['id'] as String,
      extractionStatus: json['extractionStatus'] as String? ?? '',
      verificationStatus: json['verificationStatus'] as String? ?? '',
      updatedAt: json['updatedAt'] as String?,
      activePlan: json['activePlan'] == true,
      patientReviewReason: json['patientReviewReason'] as String?,
      medications: extracted == null
          ? null
          : [
              for (final item in (extracted['medications'] as List? ?? const []))
                if (item is Map<String, dynamic>) ExtractedMedicine.fromJson(item),
            ],
      investigations: extracted == null
          ? null
          : [
              for (final item in (extracted['investigations'] as List? ?? const []))
                if (item is Map<String, dynamic>) ExtractedInvestigation.fromJson(item),
            ],
    );
  }

  final String id;
  final String extractionStatus;
  final String verificationStatus;
  final String? updatedAt;
  final bool activePlan;
  final String? patientReviewReason;

  /// Null when the backend sent no `extractedDetails` (it sends them only while verification is pending).
  final List<ExtractedMedicine>? medications;
  final List<ExtractedInvestigation>? investigations;

  bool get hasExtractedDetails => medications != null;
}

/// The status reply: `GET /sessions/{id}/prescriptions/current` (api.ts:82-85).
class CurrentPrescriptionState {
  const CurrentPrescriptionState({this.activePlan, this.latestSubmission});

  factory CurrentPrescriptionState.fromJson(Map<String, dynamic> json) {
    final plan = json['activePlan'];
    final latest = json['latestSubmission'];
    return CurrentPrescriptionState(
      activePlan: plan is Map<String, dynamic> ? PrescriptionRecord.fromJson(plan) : null,
      latestSubmission: latest is Map<String, dynamic> ? PrescriptionSubmission.fromJson(latest) : null,
    );
  }

  final PrescriptionRecord? activePlan;
  final PrescriptionSubmission? latestSubmission;
}
