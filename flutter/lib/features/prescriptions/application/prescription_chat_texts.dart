import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

// The chat texts of the prescription upload journey, copied from the PWA.
// KNOWN ISSUE #40 (copied): every message the app adds itself after an upload is Hindi only, even
// in the English screen (App.tsx:365-387 sets text = textHi). Only the upload error has an English version.

/// Shown as a Sehat Saathi message while the upload runs (App.tsx:1002).
const prescriptionReadingText = 'मैं आपकी पर्ची देख रही हूँ…';

/// A message's text and its sections.
typedef PrescriptionChatContent = ({String text, List<ChatSection> sections});

/// What the AI read, while a health worker has not yet checked it (services/prescription-extraction-chat.ts:5-45).
/// Null unless the submission has extracted details and is still awaiting verification.
PrescriptionChatContent? pendingPrescriptionChatContent(
  PrescriptionSubmission? submission, {
  required bool hasActivePlan,
}) {
  final medications = submission?.medications;
  final investigations = submission?.investigations ?? const <ExtractedInvestigation>[];
  if (submission == null ||
      medications == null ||
      !const ['PENDING_VERIFICATION', 'UNVERIFIED'].contains(submission.verificationStatus)) {
    return null;
  }
  const unclear = 'लिखावट स्पष्ट नहीं है';
  final sections = <ChatSection>[
    if (submission.extractionStatus == 'REVIEW_REQUIRED')
      const ChatSection(body: 'कुछ लिखावट साफ़ नहीं है। स्वास्थ्यकर्मी नीचे दी गई जानकारी की जाँच करेंगे।'),
    if (medications.isNotEmpty)
      ChatSection(
        title: 'दवाइयाँ',
        bullets: [
          for (final medicine in medications)
            [
              medicine.name,
              for (final part in [medicine.strength, medicine.frequency, medicine.timing])
                if (part != null && part.isNotEmpty) part,
              if (medicine.uncertain) unclear,
            ].join(' — '),
        ],
      ),
    if (investigations.isNotEmpty)
      ChatSection(
        title: 'जाँच',
        bullets: [for (final test in investigations) '${test.name}${test.uncertain ? ' — $unclear' : ''}'],
      ),
    if (medications.isEmpty && investigations.isEmpty)
      const ChatSection(body: 'पर्ची में कोई दवा या जाँच अभी स्पष्ट रूप से नहीं पढ़ी जा सकी।'),
    const ChatSection(
      title: 'सत्यापन बाकी है',
      body:
          'यह जानकारी आपकी पर्ची से AI द्वारा निकाली गई है और अभी स्वास्थ्यकर्मी द्वारा सत्यापित नहीं है। '
          'सत्यापन के बाद ही इस पर्ची से दवा रिमाइंडर शुरू किए जा सकते हैं।',
    ),
  ];
  return (
    text: hasActivePlan ? 'आपकी नई पर्ची से मुझे यह जानकारी मिली है:' : 'आपकी पर्ची से मुझे यह जानकारी मिली है:',
    sections: sections,
  );
}

/// The message after a successful upload (App.tsx:1036-1066). [state] is the one status check made right after the
/// upload, or null when that check failed.
PrescriptionChatContent uploadOutcomeContent(PrescriptionRecord upload, CurrentPrescriptionState? state) {
  final verified = upload.verificationStatus == 'VERIFIED';
  const pendingText =
      'पर्ची की जानकारी की जाँच बाकी है। स्वास्थ्यकर्मी द्वारा सत्यापन होने तक रिमाइंडर चालू नहीं किए जा सकते।';
  if (verified) {
    // Not reachable with today's backend (it never verifies at upload). PARITY TODO (reminders): the reminder offer
    // that follows this message (App.tsx:1068-1079) arrives with the reminders feature.
    final lines = [
      for (final medicine in upload.medications)
        if ((medicine.normalizedName ?? medicine.medicationName ?? '').trim().isNotEmpty)
          _verifiedMedicineLine(medicine),
    ];
    return (
      text: 'पर्ची में सत्यापित दवा की जानकारी:\n${lines.join('\n')}\n\nदवा की जानकारी सत्यापित हो गई है।',
      sections: const [],
    );
  }
  // Only the status of THIS upload counts (App.tsx:1050-1051).
  final latest = state?.latestSubmission?.id == upload.id ? state?.latestSubmission : null;
  final activePlan = state?.activePlan;
  final pending = pendingPrescriptionChatContent(
    latest,
    hasActivePlan: activePlan != null && activePlan.id != upload.id,
  );
  if (pending != null) return pending;
  final status = latest?.verificationStatus;
  if (status == 'REJECTED' || status == 'NEEDS_RESUBMISSION') {
    final reason = latest?.patientReviewReason;
    final text = reason != null && reason.isNotEmpty
        ? reason
        : status == 'NEEDS_RESUBMISSION'
        ? 'पर्ची की साफ़ फोटो या PDF दोबारा अपलोड करें।'
        : 'यह पर्ची सत्यापित नहीं हो सकी। कृपया स्वास्थ्यकर्मी से संपर्क करें।';
    return (text: text, sections: const []);
  }
  return (text: pendingText, sections: const []);
}

/// `• name — strength • dosage • frequency` (App.tsx:1045-1047, dosageText at medicine-reminder.service.ts:246-247).
String _verifiedMedicineLine(PrescriptionMedicine medicine) {
  final name = (medicine.normalizedName ?? medicine.medicationName ?? '').trim();
  final dose = [medicine.strength, medicine.dosage].where((part) => part != null && part.isNotEmpty).join(' • ');
  final frequency = medicine.frequency;
  return '• $name — ${dose.isEmpty ? 'खुराक की पुष्टि करें' : dose}'
      '${frequency != null && frequency.isNotEmpty ? ' • $frequency' : ''}';
}

/// The upload error bubble (App.tsx:1023-1030): English and Hindi texts around the error's own (English) message.
({String text, String textHi}) uploadErrorTexts(Object error) {
  final message = switch (error) {
    VdaApiError e => e.message,
    AppException e => e.message,
    _ => '',
  };
  return (
    text: 'Prescription upload notice: ${message.isNotEmpty ? message : 'Unable to upload file to backend.'}',
    textHi: 'पर्ची अपलोड सूचना: ${message.isNotEmpty ? message : 'फाइल सर्वर तक नहीं पहुँच पाई।'}',
  );
}

/// The notice when a health worker decides on a prescription (App.tsx:517-533). Only a decision gets a notice.
/// KNOWN ISSUE #47 (copied): any language other than exactly `hi` gets English.
String? prescriptionDecisionNotice(String verificationStatus, String lang) {
  final hi = lang == 'hi';
  return switch (verificationStatus) {
    'VERIFIED' =>
      hi ? 'कम्युनिटी हेल्थ ऑफिसर (CHO) ने आपकी पर्ची मंज़ूर कर दी है। दवाइयाँ देखें और रिमाइंडर सेट करें।' : 'The Community Health Officer (CHO) has approved your prescription. Check your medicines and set reminders.',
    'REJECTED' =>
      hi
          ? 'आपकी पर्ची मंज़ूर नहीं हुई। कृपया दवाइयाँ टैब में स्थिति देखें।'
          : 'Your prescription was not approved. Check the Medicines tab.',
    'NEEDS_RESUBMISSION' =>
      hi
          ? 'आपकी पर्ची के लिए साफ़ फोटो चाहिए। कृपया दवाइयाँ टैब देखें।'
          : 'A clearer prescription is needed. Check the Medicines tab.',
    _ => null,
  };
}
