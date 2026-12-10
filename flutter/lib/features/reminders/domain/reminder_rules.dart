// The reminder rules that need no storage: India dates, ids, reading clock times and building a reminder draft from
// a prescription. Copied from vda-mobile/src/services/medicine-reminder.service.ts:166-392, bugs included.

import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';

/// A snooze reminds once more after this long (:11).
const snoozeDuration = Duration(minutes: 15);

/// KNOWN ISSUE #7 (copied): counted per medicine per day, not per dose time (:12, :1008).
const maxSnoozesPerSlot = 1;

/// The dose text when the prescription gives neither strength nor dosage (:246-247).
const confirmDoseText = 'खुराक की पुष्टि करें';

const _lowConfidenceReason = 'OCR में इस दवा की जानकारी साफ़ नहीं है। नाम और समय देखकर पुष्टि करें।';
const _unclearTimeReason = 'समय पर्ची में साफ़ नहीं है। अपनी सुविधा का समय चुनें।';

/// India is UTC+05:30 all year (no daylight saving).
const _indiaOffset = Duration(hours: 5, minutes: 30);

String _two(int value) => value.toString().padLeft(2, '0');

/// The India calendar date `YYYY-MM-DD` of [moment], whatever the phone's time zone (:166-171).
/// KNOWN ISSUE #11 (copied): day keys use India time, but alarms ring at the phone's clock time.
String indiaDateKey(DateTime moment) {
  final india = moment.toUtc().add(_indiaOffset);
  return '${india.year.toString().padLeft(4, '0')}-${_two(india.month)}-${_two(india.day)}';
}

/// The date key [days] days before [day] (:175-178).
String previousDateKey(String day, [int days = 1]) {
  final parts = day.split('-').map(int.parse).toList();
  final date = DateTime.utc(parts[0], parts[1], parts[2] - days);
  return '${date.year.toString().padLeft(4, '0')}-${_two(date.month)}-${_two(date.day)}';
}

/// [moment] as JavaScript's `toISOString()` writes it: UTC with milliseconds, for example
/// `2026-12-09T06:40:12.345Z`.
String isoTimestamp(DateTime moment) =>
    DateTime.fromMillisecondsSinceEpoch(moment.millisecondsSinceEpoch, isUtc: true).toIso8601String();

/// The time `HH:MM` inside a stored `scheduledAt` (JavaScript `slice(11, 16)`).
String timeOfScheduledAt(String scheduledAt) => scheduledAt.length >= 16
    ? scheduledAt.substring(11, 16)
    : (scheduledAt.length > 11 ? scheduledAt.substring(11) : '');

/// The India date of a stored `scheduledAt` (`localDateKey(new Date(scheduledAt))`).
String dateOfScheduledAt(String scheduledAt) => indiaDateKey(DateTime.parse(scheduledAt));

/// One dose occurrence: `patientId|prescriptionId|planRevision|medicineId|date|time` (:182-187).
String occurrenceIdentity(
  String patientId,
  LocalMedicineReminder reminder,
  String scheduledDate,
  String scheduledTime,
) => [
  patientId,
  reminder.prescriptionId,
  reminder.planRevision,
  reminder.medicineId,
  scheduledDate,
  scheduledTime,
].join('|');

/// The notification id for [value]: FNV-1a 32-bit over UTF-16 code units, mod 2,000,000,000, and 0 becomes 1
/// (:189-196). The same ids as the PWA, so alarms can be matched and cancelled the same way.
int reminderNotificationId(String value) {
  var hash = 2166136261;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 16777619) & 0xFFFFFFFF;
  }
  final id = hash % 2000000000;
  return id == 0 ? 1 : id;
}

/// How many times a day the prescription's frequency text asks for, or null when it does not say (:198-204).
int? frequencyCount(String? frequency) {
  final value = (frequency ?? '').toLowerCase();
  if (RegExp(r'\b(three times|tds|tid|3 times)\b').hasMatch(value)) return 3;
  if (RegExp(r'\b(twice|bd|bid|2 times)\b').hasMatch(value)) return 2;
  if (RegExp(r'\b(once|od|daily|1 time)\b').hasMatch(value)) return 1;
  return null;
}

/// The result of reading a clock time from text (`ParsedReminderTime`, :206).
class ParsedReminderTime {
  const ParsedReminderTime({this.value, required this.ambiguous, this.hour, this.minute});

  /// `HH:MM` (24-hour) when the time is clear.
  final String? value;

  /// True when a time was found but morning or evening was not said (for example "7 बजे").
  final bool ambiguous;
  final int? hour;
  final int? minute;
}

/// Hindi number words, in the PWA's order (:208-211).
const _hindiNumberWords = {
  'एक': '1',
  'दो': '2',
  'तीन': '3',
  'चार': '4',
  'पांच': '5',
  'पाँच': '5',
  'छह': '6',
  'सात': '7',
  'आठ': '8',
  'नौ': '9',
  'दस': '10',
  'ग्यारह': '11',
  'बारह': '12',
};

/// Lower-cases and turns Hindi number words into digits (:213-214).
/// KNOWN ISSUE #49 (copied): the words are replaced inside other words too, so "दोपहर" (afternoon) becomes
/// "2पहर" and is no longer recognised as afternoon.
String _normalizeTimeWords(String value) {
  var result = value.toLowerCase();
  for (final entry in _hindiNumberWords.entries) {
    result = result.replaceAll(entry.key, entry.value);
  }
  return result;
}

final _clockPattern = RegExp(
  r"(?:^|\s)(\d{1,2})(?::(\d{2}))?\s*(?:बजे|baje|o'?clock|am|a\.m\.|pm|p\.m\.)?",
  caseSensitive: false,
);
final _amPattern = RegExp(r'\b(?:am|a\.m\.)\b|सुबह|morning');
final _pmPattern = RegExp(r'\b(?:pm|p\.m\.)\b|दोपहर|शाम|रात|afternoon|evening|night');

/// Reads a clock time the patient gave, without guessing morning or evening when it was not said (:216-234).
ParsedReminderTime parseReminderTime(String input) {
  final normalized = _normalizeTimeWords(input);
  final match = _clockPattern.firstMatch(normalized);
  if (match == null) return const ParsedReminderTime(ambiguous: false);
  final hourText = match.group(1)!;
  final hour = int.parse(hourText);
  final minute = int.parse(match.group(2) ?? '0');
  if (minute > 59 || hour > 23 || hour == 0) return const ParsedReminderTime(ambiguous: false);
  final start = match.start - 16 < 0 ? 0 : match.start - 16;
  final end = match.start + match.group(0)!.length + 12;
  final prefix = normalized.substring(start, end > normalized.length ? normalized.length : end);
  final isAm = _amPattern.hasMatch(prefix);
  final isPm = _pmPattern.hasMatch(prefix);
  if (isAm && isPm) return const ParsedReminderTime(ambiguous: false);
  // A leading zero (08:00) and 13:00-23:59 are 24-hour times. A plain "7 बजे" waits for morning or evening.
  final isExplicit24Hour = hour > 12 || (hourText.length == 2 && hourText.startsWith('0'));
  if (!isAm && !isPm && !isExplicit24Hour && hour <= 12) {
    return ParsedReminderTime(ambiguous: true, hour: hour, minute: minute);
  }
  final hour24 = isPm && hour < 12
      ? hour + 12
      : isAm && hour == 12
      ? 0
      : hour;
  return ParsedReminderTime(value: '${_two(hour24)}:${_two(minute)}', ambiguous: false);
}

/// The daily times of a medicine: a clock time only when the prescription states one clearly, otherwise empty
/// slots for the patient to fill; one slot per daily dose (:236-244).
List<String> mappedTimes(PrescriptionMedicine medicine) {
  final source = '${medicine.frequency ?? ''} ${medicine.timing ?? ''} ${medicine.instructions ?? ''}';
  final parsed = parseReminderTime(source);
  final count = frequencyCount(medicine.frequency);
  final explicit = [if (parsed.value != null) parsed.value!];
  final required = count ?? (explicit.isNotEmpty ? explicit.length : 1);
  return [...explicit, for (var i = explicit.length; i < required; i++) ''];
}

bool _present(String? value) => value != null && value.isNotEmpty;

/// `strength • dosage`, or "खुराक की पुष्टि करें" (:246-247).
String dosageText(PrescriptionMedicine medicine) {
  final parts = [medicine.strength, medicine.dosage].where(_present).join(' • ');
  return parts.isEmpty ? confirmDoseText : parts;
}

/// Builds a reminder draft from a prescription the backend sent (`prescriptionToReminderDraft`, :307-361).
/// Only a health-worker-verified prescription gets medicines; any other status gives an empty list.
PrescriptionReminderDraft prescriptionToReminderDraft({
  required String patientId,
  required String recordId,
  required String draftId,
  required DateTime now,
  String? extractionStatus,
  String? verificationStatus,
  bool activePlan = false,
  int? planRevision,
  String? patientReviewReason,
  List<PrescriptionMedicine> medications = const [],
}) {
  final rawExtraction =
      (_present(extractionStatus)
              ? extractionStatus!
              : medications.isNotEmpty
              ? 'EXTRACTED'
              : 'REVIEW_REQUIRED')
          .toUpperCase();
  final extraction = switch (rawExtraction) {
    'APPROVED' => 'APPROVED',
    'EXTRACTED' => 'EXTRACTED',
    'EXTRACTION_FAILED' || 'FAILED' => 'EXTRACTION_FAILED',
    _ => 'REVIEW_REQUIRED',
  };
  final verification = _present(verificationStatus) ? verificationStatus! : 'UNVERIFIED';
  // Only a plan a health worker verified may become the phone's medicine list.
  final trusted = verification == 'VERIFIED';
  final reviewReason = patientReviewReason?.trim();
  final medicines = <DraftMedicineReminder>[];
  if (trusted) {
    for (var index = 0; index < medications.length; index++) {
      final medicine = medications[index];
      final name = (_present(medicine.normalizedName) ? medicine.normalizedName! : medicine.medicationName ?? '')
          .trim();
      if (name.isEmpty) continue;
      final confidence = _present(medicine.confidence) ? medicine.confidence! : 'LOW';
      final lowConfidence = confidence.toUpperCase() == 'LOW';
      final times = mappedTimes(medicine);
      final requiresTimeConfirmation = times.any((time) => time.isEmpty);
      medicines.add(
        DraftMedicineReminder(
          id: '$recordId-$index',
          medicineIndex: index,
          medicineName: name,
          dosageText: dosageText(medicine),
          frequency: _present(medicine.frequency) ? medicine.frequency : null,
          timing: _present(medicine.timing) ? medicine.timing : null,
          duration: _present(medicine.duration) ? medicine.duration : null,
          times: times,
          enabled: verification == 'VERIFIED',
          requiresConfirmation: lowConfidence || requiresTimeConfirmation,
          confirmed: !lowConfidence,
          uncertaintyReason: lowConfidence
              ? _lowConfidenceReason
              : requiresTimeConfirmation
              ? _unclearTimeReason
              : null,
        ),
      );
    }
  }
  return PrescriptionReminderDraft(
    id: draftId,
    patientId: patientId,
    // The context endpoint needs the database record id, not the public `prescriptionId` (:322-324).
    prescriptionId: recordId,
    createdAt: isoTimestamp(now),
    extractionStatus: trusted
        ? extraction
        : extraction == 'EXTRACTION_FAILED'
        ? 'EXTRACTION_FAILED'
        : 'REVIEW_REQUIRED',
    verificationStatus: verification,
    activePlan: activePlan,
    // `planRevision || 1`: a missing or zero revision becomes 1.
    planRevision: planRevision == null || planRevision == 0 ? 1 : planRevision,
    patientReviewReason: reviewReason == null || reviewReason.isEmpty ? null : reviewReason,
    medicines: medicines,
  );
}

/// [prescriptionToReminderDraft] for a prescription record (the upload reply or the verified plan).
PrescriptionReminderDraft draftFromRecord(String patientId, PrescriptionRecord record, String draftId, DateTime now) =>
    prescriptionToReminderDraft(
      patientId: patientId,
      recordId: record.id,
      draftId: draftId,
      now: now,
      extractionStatus: record.extractionStatus,
      verificationStatus: record.verificationStatus,
      activePlan: record.activePlan,
      planRevision: record.planRevision,
      patientReviewReason: record.patientReviewReason,
      medications: record.medications,
    );

/// [prescriptionToReminderDraft] for the newest submission in the status reply. It has no medicines and no plan
/// revision for the PWA (`PatientPrescriptionLatestSubmission`, api.ts:69-80), so its draft never has medicines.
PrescriptionReminderDraft draftFromSubmission(
  String patientId,
  PrescriptionSubmission submission,
  String draftId,
  DateTime now,
) => prescriptionToReminderDraft(
  patientId: patientId,
  recordId: submission.id,
  draftId: draftId,
  now: now,
  extractionStatus: submission.extractionStatus,
  verificationStatus: submission.verificationStatus,
  activePlan: submission.activePlan,
  patientReviewReason: submission.patientReviewReason,
);

/// A draft from the verified plan already saved on the phone (`localPrescriptionToReminderDraft`, :364-392).
/// Every medicine starts switched off: the patient chooses which reminders to turn on.
PrescriptionReminderDraft localPrescriptionToReminderDraft(String patientId, LocalPrescription prescription) =>
    PrescriptionReminderDraft(
      id: 'local-reminder-draft:${prescription.id}:${prescription.planRevision}',
      patientId: patientId,
      prescriptionId: prescription.id,
      createdAt: prescription.processedAt,
      extractionStatus: 'APPROVED',
      verificationStatus: prescription.verificationStatus,
      activePlan: prescription.activePlan,
      planRevision: prescription.planRevision,
      medicines: [
        for (final medicine in prescription.medicines)
          DraftMedicineReminder(
            id: medicine.id,
            medicineIndex: medicine.medicineIndex,
            medicineName: medicine.medicineName,
            dosageText: medicine.dosageText,
            frequency: medicine.frequency,
            timing: medicine.extractedTimingText,
            times: List.filled(frequencyCount(medicine.frequency) ?? 1, ''),
            enabled: false,
            requiresConfirmation: medicine.requiresConfirmation,
            confirmed: medicine.confirmed,
            uncertaintyReason: medicine.uncertaintyReason,
          ),
      ],
    );

// ---------------------------------------------------------------------------------------------------------------
// Which chat questions are about medicines (:249-305). The patterns are copied character for character. As in
// JavaScript, `\b` only treats English letters, digits and `_` as word letters.
// ---------------------------------------------------------------------------------------------------------------

final _medicineQuestionPattern = RegExp(
  r'(?:\b(?:medicine|medicines|medication|dose|dosage|tablet|tablets|pill|pills|reminder|reminders|prescription|dawai|dava)\b|दवाई|दवाइ|दवा|मेडिसिन|औषधि|गोली|गोलियां|खुराक|पर्ची|टैबलेट|रिमाइंडर|(?:कब|समय|कितनी बार)\s*(?:लेना|लूं|लूँ|लें|खाना|दवा|गोली|टैबलेट|रिमाइंडर)|(?:सुबह|शाम|रात)\s*(?:की|को)?\s*(?:दवा|गोली|टैबलेट|रिमाइंडर))',
  caseSensitive: false,
);
final _unsafeMedicineActionPattern = RegExp(
  r'(?:\b(?:increase|decrease|stop|start|change|adjust|double)\b.{0,32}\b(?:dose|dosage|medicine|medication|pill)\b|\b(?:taking double|double the dose|stop taking)\b|दवा\s*(?:बढ़ाना|घटाना|बंद|बदलना|शुरू)|(?:डबल|दोगुनी)\s*(?:खुराक|dose)|(?:दो|2)\s*(?:गोली|tablet|tablets|pills?)|(?:dose|dawa|medicine|dosage|medication)\s+(?:increase|decrease|stop|start|change|adjust|double|kam|zyada|badhana|ghatana|band))',
  caseSensitive: false,
);
final _medicineEducationPattern = RegExp(
  r'(?:किस\s*(?:लिए|काम)|kis\s*(?:liye|liye)|क्या\s*(?:करती|करता|है)|kya\s*(?:karti|karta)|क्या\s*काम|what\s*(?:does|is)|why\s*(?:is|was)|use\s*(?:करते|करती|hoti|hota|hai)|क्यों\s*(?:दी|दिया|लिखी)|kyon\s*(?:di|likhi)|काम\s*(?:की|का|है))',
  caseSensitive: false,
);

// Only explicit reminder questions enter the device reminder path (:258-260).
final _reminderQueryPattern = RegExp(r'(?:reminder|रिमाइंडर)', caseSensitive: false);
final _namedMedicineTimingPattern = RegExp(
  r'\b(?:kab\s+(?:leni|lena|loon|lu)\s+hai|when\s+(?:should\s+i\s+)?take)\b|कब\s*(?:लेनी|लेना|लूं|लूँ|लें)\s*है',
  caseSensitive: false,
);
final _followUpPattern = RegExp(
  r'(?:\b(?:ye|this|it|these|them)\b|इसे|इसको|इन्हें|इनको|कब|समय|timing|time|सुबह|शाम)',
  caseSensitive: false,
);
final _doseDecisionPattern = RegExp(
  r'(?:\b(?:should i|can i|what should i|kya main|abhi|now)\b.{0,40}\b(?:take|skip|double|le\s*lu|loon|lena)\b|(?:क्या\s*मैं|अभी|अब).{0,40}(?:ले\s*लूं|ले\s*लूँ|छोड़\s*दूं|दोगुनी)|\bkya\s*kar(?:u|un|oon)\b|क्या\s*कर(?:ूँ|ूं|ें))',
  caseSensitive: false,
);
final _correctionPattern = RegExp(
  r'\b(?:galti|galat|accidental(?:ly)?|mistake|wrong)\b.{0,45}\b(?:taken|mark|le\s*li|liya)\b|गलती.{0,45}(?:ले ली|मार्क|दर्ज)',
  caseSensitive: false,
);
final _streakPattern = RegExp(
  r'\b(?:streak|lagatar|continuous)\b|लगातार.{0,25}(?:दिन|दवा)|स्ट्रीक',
  caseSensitive: false,
);
final _pendingPattern = RegExp(
  r'\b(?:pending|remaining|left to take|baaki|baki)\b|बाकी|लंबित|पेंडिंग',
  caseSensitive: false,
);
final _missedPattern = RegExp(r'\b(?:miss(?:ed)?|skip(?:ped)?|bhool|chhoot)\b|छूट|भूल|मिस', caseSensitive: false);
final _missedListPattern = RegExp(
  r'\b(?:show|list|dikhao|kal|yesterday|which|kaunsi|konsi)\b|दिखाओ|कौनसी|कौन\s*सी|कल',
  caseSensitive: false,
);

/// Whether the question names a confirmed medicine of the patient's prescription (:262-267).
bool _hasNamedPrescriptionMedicine(String query, LocalPrescription prescription) {
  final normalized = query.toLowerCase();
  return prescription.medicines.any(
    (medicine) => medicine.confirmed && normalized.contains(medicine.medicineName.toLowerCase()),
  );
}

/// The route of a chat question about the prescription (`classifyPrescriptionMedicineQuery`, :269-283):
/// `MEDICATION_SAFETY`, `REMINDER_QUERY`, `MEDICINE_EDUCATION`, `PRESCRIPTION_FACT` or `NONE`. Anything but `NONE`
/// asks Sehat Saathi to answer from the verified prescription (`prescription_context_required`).
String classifyPrescriptionMedicineQuery(String query, MedicineReminderSnapshot snapshot) {
  final prescription = snapshot.activePrescription;
  final normalized = query.toLowerCase();
  final hasNamedMedicine = prescription != null && _hasNamedPrescriptionMedicine(query, prescription);
  if (isUnsafeMedicineAction(query)) return 'MEDICATION_SAFETY';
  if (_reminderQueryPattern.hasMatch(normalized)) return 'REMINDER_QUERY';
  if (_medicineEducationPattern.hasMatch(normalized)) return 'MEDICINE_EDUCATION';
  if (_medicineQuestionPattern.hasMatch(query) || hasNamedMedicine || _namedMedicineTimingPattern.hasMatch(query)) {
    return 'PRESCRIPTION_FACT';
  }
  return 'NONE';
}

/// A short follow-up such as "ye kab lena hai?" after a message the app wrote about the prescription (:286).
bool isPrescriptionMedicineFollowUp(String query) => _followUpPattern.hasMatch(query.trim());

/// A question about changing, stopping or doubling a dose (:289). Only a routing guard: the backend decides.
bool isUnsafeMedicineAction(String query) => _unsafeMedicineActionPattern.hasMatch(query);

/// Which adherence question the phone answers itself, with no server call (`classifyAdherenceQuestion`, :291-305):
/// `PENDING` (today), `MISSED` (yesterday), `STREAK` or `CORRECTION`. Null for every other question, and for any
/// question that also asks what to do about a dose ("should I take it now?"): those go to Sehat Saathi.
String? classifyAdherenceQuestion(String query) {
  if (isUnsafeMedicineAction(query) || _doseDecisionPattern.hasMatch(query)) return null;
  if (_correctionPattern.hasMatch(query)) return 'CORRECTION';
  if (_streakPattern.hasMatch(query)) return 'STREAK';
  final medicine = _medicineQuestionPattern.hasMatch(query);
  if (medicine && _pendingPattern.hasMatch(query)) return 'PENDING';
  if (medicine && _missedPattern.hasMatch(query) && _missedListPattern.hasMatch(query)) return 'MISSED';
  return null;
}
