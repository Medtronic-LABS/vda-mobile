// The medicine reminder data kept on the phone, with the PWA's field names, so the saved JSON has the same shape
// as the PWA's `medicine-reminder-store-v1` (vda-mobile/src/services/medicine-reminder.service.ts:14-160).
//
// The stored classes are mutable on purpose: the reminder service reads the whole store, changes it and writes it
// back, as the PWA does. Screens only read them, through a [MedicineReminderSnapshot].

/// A verification status: `UNVERIFIED`, `PENDING_VERIFICATION`, `VERIFIED`, `REJECTED`, `NEEDS_RESUBMISSION` or
/// `SUPERSEDED` (medicine-reminder.service.ts:39-45).
typedef VerificationStatus = String;

/// What the patient recorded for one dose: `TAKEN`, `SKIPPED` or `NOT_TAKEN` (medicine-reminder.service.ts:47).
/// `SKIPPED` exists in the data but no button records it.
typedef AdherenceAction = String;

/// Notification permission as the reminder screens show it: `granted`, `denied`, `unavailable` (no phone
/// notifications at all) or `unknown` (not checked yet, or setting up notifications failed).
typedef NotificationPermissionState = String;

/// One medicine of a prescription saved on the phone (`LocalPrescriptionMedicine`, :98-109).
class LocalPrescriptionMedicine {
  LocalPrescriptionMedicine({
    required this.id,
    required this.medicineIndex,
    required this.medicineName,
    required this.dosageText,
    this.frequency,
    this.administrationInstruction,
    this.extractedTimingText,
    required this.confirmed,
    required this.requiresConfirmation,
    this.uncertaintyReason,
  });

  factory LocalPrescriptionMedicine.fromJson(Map<String, dynamic> json) => LocalPrescriptionMedicine(
    id: json['id']?.toString() ?? '',
    medicineIndex: (json['medicineIndex'] as num?)?.toInt() ?? 0,
    medicineName: json['medicineName']?.toString() ?? '',
    dosageText: json['dosageText']?.toString() ?? '',
    frequency: json['frequency'] as String?,
    administrationInstruction: json['administrationInstruction'] as String?,
    extractedTimingText: json['extractedTimingText'] as String?,
    confirmed: json['confirmed'] == true,
    requiresConfirmation: json['requiresConfirmation'] == true,
    uncertaintyReason: json['uncertaintyReason'] as String?,
  );

  String id;
  int medicineIndex;
  String medicineName;
  String dosageText;
  String? frequency;
  String? administrationInstruction;
  String? extractedTimingText;
  bool confirmed;
  bool requiresConfirmation;
  String? uncertaintyReason;

  Map<String, dynamic> toJson() => {
    'id': id,
    'medicineIndex': medicineIndex,
    'medicineName': medicineName,
    'dosageText': dosageText,
    'frequency': frequency,
    'administrationInstruction': administrationInstruction,
    'extractedTimingText': extractedTimingText,
    'confirmed': confirmed,
    'requiresConfirmation': requiresConfirmation,
    if (uncertaintyReason != null) 'uncertaintyReason': uncertaintyReason,
  };
}

/// A prescription saved on the phone (`LocalPrescription`, :111-119).
class LocalPrescription {
  LocalPrescription({
    required this.id,
    required this.processedAt,
    required this.status,
    required this.verificationStatus,
    required this.activePlan,
    required this.planRevision,
    required this.medicines,
  });

  factory LocalPrescription.fromJson(Map<String, dynamic> json) => LocalPrescription(
    id: json['id']?.toString() ?? '',
    processedAt: json['processedAt']?.toString() ?? '',
    status: json['status']?.toString() ?? 'PENDING_VERIFICATION',
    verificationStatus: json['verificationStatus']?.toString() ?? 'UNVERIFIED',
    activePlan: json['activePlan'] == true,
    planRevision: (json['planRevision'] as num?)?.toInt() ?? 1,
    medicines: [
      for (final item in (json['medicines'] as List? ?? const []))
        if (item is Map<String, dynamic>) LocalPrescriptionMedicine.fromJson(item),
    ],
  );

  String id;
  String processedAt;

  /// `PROCESSING`, `PENDING_VERIFICATION`, `VERIFIED`, `REVIEW_REQUIRED` or `EXTRACTION_FAILED`.
  String status;
  VerificationStatus verificationStatus;
  bool activePlan;
  int planRevision;
  List<LocalPrescriptionMedicine> medicines;

  Map<String, dynamic> toJson() => {
    'id': id,
    'processedAt': processedAt,
    'status': status,
    'verificationStatus': verificationStatus,
    'activePlan': activePlan,
    'planRevision': planRevision,
    'medicines': [for (final medicine in medicines) medicine.toJson()],
  };
}

/// One medicine reminder with its daily times (`LocalMedicineReminder`, :78-96).
class LocalMedicineReminder {
  LocalMedicineReminder({
    required this.id,
    required this.prescriptionId,
    required this.planRevision,
    required this.medicineId,
    required this.medicineIndex,
    required this.medicineName,
    required this.dosageText,
    this.frequency,
    required this.times,
    required this.startDate,
    this.endDate,
    required this.active,
    required this.confirmed,
    this.uncertaintyReason,
    required this.notificationIds,
    required this.createdAt,
  });

  factory LocalMedicineReminder.fromJson(Map<String, dynamic> json) => LocalMedicineReminder(
    id: json['id']?.toString() ?? '',
    prescriptionId: json['prescriptionId']?.toString() ?? '',
    planRevision: (json['planRevision'] as num?)?.toInt() ?? 1,
    medicineId: json['medicineId']?.toString() ?? '',
    medicineIndex: (json['medicineIndex'] as num?)?.toInt() ?? 0,
    medicineName: json['medicineName']?.toString() ?? '',
    dosageText: json['dosageText']?.toString() ?? '',
    frequency: json['frequency'] as String?,
    times: [for (final time in (json['times'] as List? ?? const [])) time.toString()],
    startDate: json['startDate']?.toString() ?? '',
    endDate: json['endDate'] as String?,
    active: json['active'] == true,
    confirmed: json['confirmed'] == true,
    uncertaintyReason: json['uncertaintyReason'] as String?,
    notificationIds: [for (final id in (json['notificationIds'] as List? ?? const [])) (id as num).toInt()],
    createdAt: json['createdAt']?.toString() ?? '',
  );

  /// `<prescription id>:<plan revision>:<medicine id>` for reminders created from a draft.
  String id;
  String prescriptionId;
  int planRevision;
  String medicineId;
  int medicineIndex;
  String medicineName;
  String dosageText;
  String? frequency;

  /// Daily times as `HH:MM` (24-hour).
  List<String> times;

  /// India date `YYYY-MM-DD`.
  String startDate;

  /// Never set by the PWA: reminders repeat every day (KNOWN ISSUE #10).
  String? endDate;
  bool active;

  /// The patient confirmed this medicine in the review.
  bool confirmed;
  String? uncertaintyReason;
  List<int> notificationIds;
  String createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'prescriptionId': prescriptionId,
    'planRevision': planRevision,
    'medicineId': medicineId,
    'medicineIndex': medicineIndex,
    'medicineName': medicineName,
    'dosageText': dosageText,
    'frequency': frequency,
    'times': times,
    'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
    'active': active,
    'confirmed': confirmed,
    if (uncertaintyReason != null) 'uncertaintyReason': uncertaintyReason,
    'notificationIds': notificationIds,
    'createdAt': createdAt,
  };
}

/// A recorded outcome (`TAKEN`, `SKIPPED`, `NOT_TAKEN`) or a snooze (`SNOOZED`) (`LocalReminderEvent`, :121-134).
class LocalReminderEvent {
  LocalReminderEvent({
    required this.id,
    this.occurrenceId,
    required this.reminderId,
    required this.medicineId,
    this.prescriptionId,
    this.planRevision,
    this.medicineIndex,
    this.scheduledDate,
    this.scheduledTime,
    required this.scheduledAt,
    required this.acknowledgedAt,
    required this.status,
  });

  factory LocalReminderEvent.fromJson(Map<String, dynamic> json) => LocalReminderEvent(
    id: json['id']?.toString() ?? '',
    occurrenceId: json['occurrenceId'] as String?,
    reminderId: json['reminderId']?.toString() ?? '',
    medicineId: json['medicineId']?.toString() ?? '',
    prescriptionId: json['prescriptionId'] as String?,
    planRevision: (json['planRevision'] as num?)?.toInt(),
    medicineIndex: (json['medicineIndex'] as num?)?.toInt(),
    scheduledDate: json['scheduledDate'] as String?,
    scheduledTime: json['scheduledTime'] as String?,
    scheduledAt: json['scheduledAt']?.toString() ?? '',
    acknowledgedAt: json['acknowledgedAt']?.toString() ?? '',
    status: json['status']?.toString() ?? '',
  );

  String id;

  /// `patientId|prescriptionId|planRevision|medicineId|date|time`. Missing on snoozes.
  String? occurrenceId;
  String reminderId;
  String medicineId;
  String? prescriptionId;
  int? planRevision;
  int? medicineIndex;

  /// India date `YYYY-MM-DD`.
  String? scheduledDate;

  /// `HH:MM`.
  String? scheduledTime;

  /// `YYYY-MM-DDTHH:MM:00+05:30`.
  String scheduledAt;
  String acknowledgedAt;

  /// `TAKEN`, `SKIPPED`, `NOT_TAKEN` or `SNOOZED`.
  String status;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (occurrenceId != null) 'occurrenceId': occurrenceId,
    'reminderId': reminderId,
    'medicineId': medicineId,
    if (prescriptionId != null) 'prescriptionId': prescriptionId,
    if (planRevision != null) 'planRevision': planRevision,
    if (medicineIndex != null) 'medicineIndex': medicineIndex,
    if (scheduledDate != null) 'scheduledDate': scheduledDate,
    if (scheduledTime != null) 'scheduledTime': scheduledTime,
    'scheduledAt': scheduledAt,
    'acknowledgedAt': acknowledgedAt,
    'status': status,
  };
}

/// Everything saved for one patient (`PatientReminderStore`, :152-158).
class PatientReminderStore {
  PatientReminderStore({
    List<LocalPrescription>? prescriptions,
    this.activePrescriptionId,
    List<LocalMedicineReminder>? reminders,
    List<LocalReminderEvent>? events,
    this.notificationPermission = 'unknown',
  }) : prescriptions = prescriptions ?? [],
       reminders = reminders ?? [],
       events = events ?? [];

  factory PatientReminderStore.fromJson(Map<String, dynamic> json) => PatientReminderStore(
    prescriptions: [
      for (final item in (json['prescriptions'] as List? ?? const []))
        if (item is Map<String, dynamic>) LocalPrescription.fromJson(item),
    ],
    activePrescriptionId: json['activePrescriptionId'] as String?,
    reminders: [
      for (final item in (json['reminders'] as List? ?? const []))
        if (item is Map<String, dynamic>) LocalMedicineReminder.fromJson(item),
    ],
    events: [
      for (final item in (json['events'] as List? ?? const []))
        if (item is Map<String, dynamic>) LocalReminderEvent.fromJson(item),
    ],
    notificationPermission: json['notificationPermission']?.toString() ?? 'unknown',
  );

  List<LocalPrescription> prescriptions;
  String? activePrescriptionId;
  List<LocalMedicineReminder> reminders;
  List<LocalReminderEvent> events;
  NotificationPermissionState notificationPermission;

  Map<String, dynamic> toJson() => {
    'prescriptions': [for (final prescription in prescriptions) prescription.toJson()],
    'activePrescriptionId': activePrescriptionId,
    'reminders': [for (final reminder in reminders) reminder.toJson()],
    'events': [for (final event in events) event.toJson()],
    'notificationPermission': notificationPermission,
  };
}

/// The whole store: one entry per patient who used this phone (`ReminderStore`, :160).
class ReminderStore {
  ReminderStore([Map<String, PatientReminderStore>? patients]) : patients = patients ?? {};

  factory ReminderStore.fromJson(Map<String, dynamic> json) => ReminderStore({
    for (final entry in (json['patients'] as Map<String, dynamic>).entries)
      entry.key: PatientReminderStore.fromJson(entry.value as Map<String, dynamic>),
  });

  final Map<String, PatientReminderStore> patients;

  Map<String, dynamic> toJson() => {
    'patients': {for (final entry in patients.entries) entry.key: entry.value.toJson()},
  };
}

/// One medicine in a reminder draft: the review the patient sees before reminders are created
/// (`DraftMedicineReminder`, :50-63).
class DraftMedicineReminder {
  const DraftMedicineReminder({
    required this.id,
    required this.medicineIndex,
    required this.medicineName,
    required this.dosageText,
    this.frequency,
    this.timing,
    this.duration,
    required this.times,
    required this.enabled,
    required this.requiresConfirmation,
    required this.confirmed,
    this.uncertaintyReason,
  });

  final String id;
  final int medicineIndex;
  final String medicineName;
  final String dosageText;
  final String? frequency;
  final String? timing;
  final String? duration;

  /// One entry per daily dose: `HH:MM`, or empty until the patient chooses a time.
  final List<String> times;
  final bool enabled;
  final bool requiresConfirmation;
  final bool confirmed;
  final String? uncertaintyReason;

  DraftMedicineReminder copyWith({List<String>? times, bool? enabled, bool? confirmed}) => DraftMedicineReminder(
    id: id,
    medicineIndex: medicineIndex,
    medicineName: medicineName,
    dosageText: dosageText,
    frequency: frequency,
    timing: timing,
    duration: duration,
    times: times ?? this.times,
    enabled: enabled ?? this.enabled,
    requiresConfirmation: requiresConfirmation,
    confirmed: confirmed ?? this.confirmed,
    uncertaintyReason: uncertaintyReason,
  );
}

/// A reminder draft built from a prescription (`PrescriptionReminderDraft`, :65-76).
class PrescriptionReminderDraft {
  const PrescriptionReminderDraft({
    required this.id,
    required this.patientId,
    required this.prescriptionId,
    required this.createdAt,
    required this.extractionStatus,
    required this.verificationStatus,
    required this.activePlan,
    required this.planRevision,
    this.patientReviewReason,
    required this.medicines,
  });

  final String id;
  final String patientId;

  /// The database record id (not the public `prescriptionId`).
  final String prescriptionId;
  final String createdAt;

  /// `EXTRACTED`, `APPROVED`, `REVIEW_REQUIRED` or `EXTRACTION_FAILED`.
  final String extractionStatus;
  final VerificationStatus verificationStatus;
  final bool activePlan;
  final int planRevision;
  final String? patientReviewReason;
  final List<DraftMedicineReminder> medicines;

  PrescriptionReminderDraft copyWith({List<DraftMedicineReminder>? medicines}) => PrescriptionReminderDraft(
    id: id,
    patientId: patientId,
    prescriptionId: prescriptionId,
    createdAt: createdAt,
    extractionStatus: extractionStatus,
    verificationStatus: verificationStatus,
    activePlan: activePlan,
    planRevision: planRevision,
    patientReviewReason: patientReviewReason,
    medicines: medicines ?? this.medicines,
  );
}

/// Today's numbers for the progress card (`MedicineReminderProgress`, :136-140).
class MedicineReminderProgress {
  const MedicineReminderProgress({
    this.scheduledToday = 0,
    this.takenToday = 0,
    this.currentStreakDays = 0,
    this.week = const [],
  });

  final int scheduledToday;
  final int takenToday;
  final int currentStreakDays;

  /// NEW DESIGN (not in the PWA; see parity/design_deviations.md): the last 7 days, oldest first, ending today,
  /// counted with the same rules as the streak. Empty when there is nothing to show.
  final List<DayAdherence> week;
}

/// One day of the week strip: how many doses were due and how many were taken.
class DayAdherence {
  const DayAdherence({required this.date, required this.scheduled, required this.taken});

  /// India date, YYYY-MM-DD.
  final String date;
  final int scheduled;
  final int taken;
}

/// What the screens show (`MedicineReminderSnapshot`, :142-150).
class MedicineReminderSnapshot {
  const MedicineReminderSnapshot({
    this.reminders = const [],
    this.progress = const MedicineReminderProgress(),
    this.notificationPermission = 'unknown',
    this.todayTakenKeys = const [],
    this.todayOutcomeByKey = const {},
    this.activePrescription,
  });

  /// Before anything is read, and after logout (App.tsx:24-31).
  static const empty = MedicineReminderSnapshot();

  /// Reminders of the active prescription and plan revision only.
  final List<LocalMedicineReminder> reminders;
  final MedicineReminderProgress progress;
  final NotificationPermissionState notificationPermission;

  /// `<reminderId>:<HH:MM>` of today's doses recorded as taken.
  final List<String> todayTakenKeys;

  /// Today's outcome per `<reminderId>:<HH:MM>`.
  final Map<String, AdherenceAction> todayOutcomeByKey;
  final LocalPrescription? activePrescription;

  MedicineReminderSnapshot withNotificationPermission(NotificationPermissionState permission) =>
      MedicineReminderSnapshot(
        reminders: reminders,
        progress: progress,
        notificationPermission: permission,
        todayTakenKeys: todayTakenKeys,
        todayOutcomeByKey: todayOutcomeByKey,
        activePrescription: activePrescription,
      );
}

/// A reminder rule was broken: `VERIFIED_PRESCRIPTION_REQUIRED` or `ACTIVE_VERIFIED_REMINDER_REQUIRED`.
class ReminderException implements Exception {
  const ReminderException(this.code);

  final String code;

  @override
  String toString() => 'ReminderException($code)';
}
