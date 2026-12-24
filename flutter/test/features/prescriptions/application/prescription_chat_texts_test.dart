import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_chat_texts.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

PrescriptionSubmission submission({
  String id = 'rec-1',
  String extraction = 'EXTRACTED',
  String verification = 'PENDING_VERIFICATION',
  String? reason,
  List<ExtractedMedicine>? medicines = const [],
  List<ExtractedInvestigation> tests = const [],
}) => PrescriptionSubmission(
  id: id,
  extractionStatus: extraction,
  verificationStatus: verification,
  patientReviewReason: reason,
  medications: medicines,
  investigations: medicines == null ? null : tests,
);

void main() {
  const upload = PrescriptionRecord(id: 'rec-1', verificationStatus: 'PENDING_VERIFICATION');

  group('what the AI read (prescription-extraction-chat.ts:5-45)', () {
    test('lists medicines and tests, marks unclear ones, and always ends with "सत्यापन बाकी है"', () {
      final content = pendingPrescriptionChatContent(
        submission(
          extraction: 'REVIEW_REQUIRED',
          medicines: const [
            ExtractedMedicine(name: 'Metformin', strength: '500 mg', frequency: 'BD', uncertain: true),
            ExtractedMedicine(name: 'Amlodipine', timing: 'सुबह'),
          ],
          tests: const [ExtractedInvestigation(name: 'HbA1c', uncertain: true)],
        ),
        hasActivePlan: false,
      )!;

      expect(content.text, 'आपकी पर्ची से मुझे यह जानकारी मिली है:');
      expect(content.sections[0].body, 'कुछ लिखावट साफ़ नहीं है। स्वास्थ्यकर्मी नीचे दी गई जानकारी की जाँच करेंगे।');
      expect(content.sections[1].title, 'दवाइयाँ');
      expect(content.sections[1].bullets, ['Metformin — 500 mg — BD — लिखावट स्पष्ट नहीं है', 'Amlodipine — सुबह']);
      expect(content.sections[2].title, 'जाँच');
      expect(content.sections[2].bullets, ['HbA1c — लिखावट स्पष्ट नहीं है']);
      expect(content.sections.last.title, 'सत्यापन बाकी है');
    });

    test('says "नई पर्ची" when another verified plan exists, and explains when nothing could be read', () {
      final content = pendingPrescriptionChatContent(submission(verification: 'UNVERIFIED'), hasActivePlan: true)!;
      expect(content.text, 'आपकी नई पर्ची से मुझे यह जानकारी मिली है:');
      expect(content.sections.first.body, 'पर्ची में कोई दवा या जाँच अभी स्पष्ट रूप से नहीं पढ़ी जा सकी।');
    });

    test('nothing when there are no extracted details or verification is no longer pending', () {
      expect(pendingPrescriptionChatContent(submission(medicines: null), hasActivePlan: false), isNull);
      expect(pendingPrescriptionChatContent(submission(verification: 'REJECTED'), hasActivePlan: false), isNull);
      expect(pendingPrescriptionChatContent(null, hasActivePlan: false), isNull);
    });
  });

  group('the message after an upload (App.tsx:1036-1066)', () {
    test('shows what was read when the status check returns this upload', () {
      final content = uploadOutcomeContent(
        upload,
        CurrentPrescriptionState(
          latestSubmission: submission(medicines: const [ExtractedMedicine(name: 'Metformin')]),
        ),
      );
      expect(content.sections[0].bullets, ['Metformin']);
    });

    test('a different submission in the status check is ignored: the pending text is shown', () {
      final content = uploadOutcomeContent(upload, CurrentPrescriptionState(latestSubmission: submission(id: 'other')));
      expect(
        content.text,
        'पर्ची की जानकारी की जाँच बाकी है। स्वास्थ्यकर्मी द्वारा सत्यापन होने तक रिमाइंडर चालू नहीं किए जा सकते।',
      );
    });

    test('a failed status check also shows the pending text', () {
      expect(uploadOutcomeContent(upload, null).text, startsWith('पर्ची की जानकारी की जाँच बाकी है।'));
    });

    test('a rejection shows the health worker reason, or the PWA fallback', () {
      CurrentPrescriptionState rejected(String status, [String? reason]) => CurrentPrescriptionState(
        latestSubmission: submission(verification: status, reason: reason, medicines: null),
      );
      expect(uploadOutcomeContent(upload, rejected('REJECTED', 'Not a prescription')).text, 'Not a prescription');
      expect(
        uploadOutcomeContent(upload, rejected('NEEDS_RESUBMISSION')).text,
        'पर्ची की साफ़ फोटो या PDF दोबारा अपलोड करें।',
      );
      expect(
        uploadOutcomeContent(upload, rejected('REJECTED')).text,
        'यह पर्ची सत्यापित नहीं हो सकी। कृपया स्वास्थ्यकर्मी से संपर्क करें।',
      );
    });

    test('an already verified upload lists the medicines with their dose', () {
      const verified = PrescriptionRecord(
        id: 'rec-1',
        verificationStatus: 'VERIFIED',
        medications: [
          PrescriptionMedicine(medicationName: 'Metformin', strength: '500 mg', frequency: 'BD'),
          PrescriptionMedicine(normalizedName: 'Amlodipine'),
          PrescriptionMedicine(medicationName: ' '),
        ],
      );
      expect(
        uploadOutcomeContent(verified, null).text,
        'पर्ची में सत्यापित दवा की जानकारी:\n• Metformin — 500 mg • BD\n• Amlodipine — खुराक की पुष्टि करें\n\n'
        'दवा की जानकारी सत्यापित हो गई है।',
      );
    });
  });

  test('upload error texts wrap the error message, with the PWA fallbacks (App.tsx:1023-1030)', () {
    final texts = uploadErrorTexts(AppException('Upload failed with status 400'));
    expect(texts.text, 'Prescription upload notice: Upload failed with status 400');
    expect(texts.textHi, 'पर्ची अपलोड सूचना: Upload failed with status 400');
    expect(uploadErrorTexts(Exception()).textHi, 'पर्ची अपलोड सूचना: फाइल सर्वर तक नहीं पहुँच पाई।');
  });

  test('a decision notice for each health worker decision, English for anything but hi (App.tsx:517-533)', () {
    expect(prescriptionDecisionNotice('VERIFIED', 'hi'), startsWith('कम्युनिटी हेल्थ ऑफिसर (CHO)'));
    expect(
      prescriptionDecisionNotice('REJECTED', 'en'),
      'Your prescription was not approved. Check the Medicines tab.',
    );
    expect(
      prescriptionDecisionNotice('NEEDS_RESUBMISSION', 'ta'),
      'A clearer prescription is needed. Check the Medicines tab.',
    );
    expect(prescriptionDecisionNotice('PENDING_VERIFICATION', 'hi'), isNull);
  });
}
