import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_rules.dart';

// Expected values marked "PWA" were produced by running the PWA's own code (medicine-reminder.service.ts) in Node.

void main() {
  group('India date keys (medicine-reminder.service.ts:166-178)', () {
    test('use India time whatever the phone time zone is', () {
      // 20:00 UTC is 01:30 the next day in India.
      expect(indiaDateKey(DateTime.utc(2026, 12, 9, 20)), '2026-12-10');
      expect(indiaDateKey(DateTime.utc(2026, 12, 9, 18, 29)), '2026-12-09');
      expect(indiaDateKey(DateTime.utc(2026, 12, 9, 18, 30)), '2026-12-10');
    });

    test('go back across month and year ends', () {
      expect(previousDateKey('2026-12-10'), '2026-12-09');
      expect(previousDateKey('2026-03-01'), '2026-02-28');
      expect(previousDateKey('2027-01-01'), '2026-12-31');
      expect(previousDateKey('2026-12-10', 10), '2026-11-30');
    });

    test('timestamps are written like JavaScript toISOString', () {
      expect(isoTimestamp(DateTime.utc(2026, 12, 9, 6, 40, 12, 345, 678)), '2026-12-09T06:40:12.345Z');
      expect(isoTimestamp(DateTime.utc(2026, 12, 9)), '2026-12-09T00:00:00.000Z');
    });
  });

  test('notification ids match the PWA hash (FNV-1a, :189-196)', () {
    expect(reminderNotificationId('user-1:rx-1:1:rx-1-0:08:00'), 804284766); // PWA
    expect(reminderNotificationId('patient:reminder:21:30'), 63602334); // PWA
    expect(reminderNotificationId('a'), 1826002220); // PWA
    expect(reminderNotificationId(''), 166136261); // PWA
    expect(reminderNotificationId('दवा'), 801978446); // PWA, Hindi text hashed by UTF-16 units
  });

  group('reading a clock time (parseReminderTime, :216-234)', () {
    // Each row: input, then the PWA's result.
    const cases = <(String, String?, bool)>[
      ('सुबह 8 बजे', '08:00', false),
      ('शाम 7 बजे', '19:00', false),
      ('रात 9:30', '21:30', false),
      ('7 बजे', null, true),
      ('08:00', '08:00', false),
      ('14:30', '14:30', false),
      ('सुबह आठ बजे', '08:00', false),
      ('सुबह 12 बजे', '00:00', false),
      ('8 am', '08:00', false),
      ('9 pm', '21:00', false),
      ('morning 7', '07:00', false),
      ('once daily after food', null, false),
      ('0 बजे', null, false),
      ('25 बजे', null, false),
      ('7:75', null, false),
      ('सुबह 8 और शाम 8', null, false),
    ];
    for (final (input, value, ambiguous) in cases) {
      test('"$input"', () {
        final parsed = parseReminderTime(input);
        expect(parsed.value, value);
        expect(parsed.ambiguous, ambiguous);
      });
    }

    test('an unclear time keeps the hour and minute it found', () {
      final parsed = parseReminderTime('7:15 बजे');
      expect(parsed.ambiguous, isTrue);
      expect(parsed.hour, 7);
      expect(parsed.minute, 15);
    });

    test('KNOWN ISSUE #49 (copied): "दोपहर" is not understood, and "रात 12 बजे" becomes 12 noon', () {
      // "दो" inside "दोपहर" is replaced by "2", so the afternoon word is lost (PWA gives the same).
      final afternoon = parseReminderTime('दोपहर 2 बजे');
      expect(afternoon.value, isNull);
      expect(afternoon.ambiguous, isTrue);
      expect(afternoon.hour, 2);
      expect(parseReminderTime('रात 12 बजे').value, '12:00');
    });
  });

  test('daily count from the frequency text (:198-204)', () {
    expect(frequencyCount('three times a day'), 3);
    expect(frequencyCount('1-0-1 BD'), 2);
    expect(frequencyCount('TDS after food'), 3);
    expect(frequencyCount('twice daily'), 2);
    expect(frequencyCount('once daily'), 1);
    expect(frequencyCount('OD'), 1);
    expect(frequencyCount('daily'), 1);
    expect(frequencyCount('SOS'), isNull);
    expect(frequencyCount(null), isNull);
  });

  group('daily times from a prescription (mappedTimes, :236-244)', () {
    test('one empty slot per daily dose when no clock time is written', () {
      expect(mappedTimes(const PrescriptionMedicine(frequency: 'twice daily', timing: 'after food')), ['', '']);
      expect(mappedTimes(const PrescriptionMedicine(frequency: 'TDS')), ['', '', '']);
      expect(mappedTimes(const PrescriptionMedicine()), ['']);
    });

    test('a clear clock time fills the first slot', () {
      expect(mappedTimes(const PrescriptionMedicine(frequency: 'once daily', timing: 'सुबह 8 बजे')), ['08:00']);
      expect(mappedTimes(const PrescriptionMedicine(frequency: 'twice daily', timing: 'सुबह 8 बजे')), ['08:00', '']);
      expect(mappedTimes(const PrescriptionMedicine(instructions: 'रात 9:30')), ['21:30']);
    });
  });

  test('dose text (:246-247)', () {
    expect(dosageText(const PrescriptionMedicine(strength: '5 mg', dosage: '1 tablet')), '5 mg • 1 tablet');
    expect(dosageText(const PrescriptionMedicine(strength: '5 mg')), '5 mg');
    expect(dosageText(const PrescriptionMedicine(strength: '', dosage: '')), 'खुराक की पुष्टि करें');
  });

  group('reminder draft from a prescription (prescriptionToReminderDraft, :307-361)', () {
    final now = DateTime.utc(2026, 12, 9, 6);

    PrescriptionReminderDraft draft(PrescriptionRecord record) => draftFromRecord('user-1', record, 'draft-1', now);

    test('a verified plan gives one medicine per named medicine', () {
      final result = draft(
        const PrescriptionRecord(
          id: 'rec-1',
          prescriptionId: 'RX-PUBLIC',
          extractionStatus: 'EXTRACTED',
          verificationStatus: 'VERIFIED',
          activePlan: true,
          planRevision: 2,
          medications: [
            PrescriptionMedicine(
              medicationName: 'T. Amlodipine',
              normalizedName: 'Amlodipine',
              strength: '5 mg',
              frequency: 'once daily',
              timing: 'सुबह 8 बजे',
              duration: '30 days',
              confidence: 'WORKER_VERIFIED',
            ),
            PrescriptionMedicine(medicationName: '  ', confidence: 'HIGH'),
            PrescriptionMedicine(medicationName: 'T. Metformin', frequency: 'twice daily', confidence: 'HIGH'),
          ],
        ),
      );
      expect(result.id, 'draft-1');
      expect(result.patientId, 'user-1');
      expect(result.prescriptionId, 'rec-1', reason: 'the record id, not the public prescriptionId');
      expect(result.createdAt, '2026-12-09T06:00:00.000Z');
      expect(result.extractionStatus, 'EXTRACTED');
      expect(result.planRevision, 2);
      expect(result.medicines.map((m) => m.medicineName), ['Amlodipine', 'T. Metformin']);

      final first = result.medicines.first;
      expect(first.id, 'rec-1-0');
      expect(first.medicineIndex, 0);
      expect(first.dosageText, '5 mg');
      expect(first.times, ['08:00']);
      expect(first.enabled, isTrue);
      expect(first.confirmed, isTrue);
      expect(first.requiresConfirmation, isFalse);
      expect(first.uncertaintyReason, isNull);
      expect(first.duration, '30 days');

      final second = result.medicines.last;
      expect(second.id, 'rec-1-2', reason: 'the index counts the skipped unnamed medicine');
      expect(second.medicineIndex, 2);
      expect(second.dosageText, 'खुराक की पुष्टि करें');
      expect(second.times, ['', '']);
      expect(second.requiresConfirmation, isTrue);
      expect(second.uncertaintyReason, 'समय पर्ची में साफ़ नहीं है। अपनी सुविधा का समय चुनें।');
    });

    test('missing or LOW confidence needs confirmation and is not confirmed', () {
      final result = draft(
        const PrescriptionRecord(
          id: 'rec-1',
          verificationStatus: 'VERIFIED',
          medications: [
            PrescriptionMedicine(medicationName: 'A', frequency: 'once daily', timing: '08:00'),
            PrescriptionMedicine(medicationName: 'B', frequency: 'once daily', timing: '08:00', confidence: 'low'),
          ],
        ),
      );
      for (final medicine in result.medicines) {
        expect(medicine.confirmed, isFalse);
        expect(medicine.requiresConfirmation, isTrue);
        expect(medicine.uncertaintyReason, 'OCR में इस दवा की जानकारी साफ़ नहीं है। नाम और समय देखकर पुष्टि करें।');
      }
    });

    test('anything not verified gets no medicines and a review status', () {
      for (final status in ['PENDING_VERIFICATION', 'REJECTED', 'NEEDS_RESUBMISSION', null]) {
        final result = draft(
          PrescriptionRecord(
            id: 'rec-1',
            extractionStatus: 'EXTRACTED',
            verificationStatus: status,
            medications: const [PrescriptionMedicine(medicationName: 'A', confidence: 'HIGH')],
          ),
        );
        expect(result.medicines, isEmpty, reason: '$status');
        expect(result.extractionStatus, 'REVIEW_REQUIRED');
        expect(result.verificationStatus, status ?? 'UNVERIFIED');
      }
      final failed = draft(const PrescriptionRecord(id: 'rec-1', extractionStatus: 'failed'));
      expect(failed.extractionStatus, 'EXTRACTION_FAILED');
    });

    test('a missing plan revision becomes 1 and the review reason is trimmed', () {
      final result = draft(
        const PrescriptionRecord(id: 'rec-1', verificationStatus: 'REJECTED', patientReviewReason: '  Blurry photo  '),
      );
      expect(result.planRevision, 1);
      expect(result.patientReviewReason, 'Blurry photo');
      expect(draft(const PrescriptionRecord(id: 'rec-1', patientReviewReason: '   ')).patientReviewReason, isNull);
    });

    test('the newest submission never has medicines', () {
      final result = draftFromSubmission(
        'user-1',
        const PrescriptionSubmission(id: 'rec-9', extractionStatus: 'EXTRACTED', verificationStatus: 'VERIFIED'),
        'draft-2',
        now,
      );
      expect(result.medicines, isEmpty);
      expect(result.planRevision, 1);
      expect(result.verificationStatus, 'VERIFIED');
    });
  });

  test('a draft from the saved plan starts with every medicine switched off (:364-392)', () {
    final saved = LocalPrescription(
      id: 'rec-1',
      processedAt: '2026-12-09T06:00:00.000Z',
      status: 'VERIFIED',
      verificationStatus: 'VERIFIED',
      activePlan: true,
      planRevision: 3,
      medicines: [
        LocalPrescriptionMedicine(
          id: 'rec-1-0',
          medicineIndex: 0,
          medicineName: 'Amlodipine',
          dosageText: '5 mg',
          frequency: 'twice daily',
          extractedTimingText: 'after food',
          confirmed: true,
          requiresConfirmation: true,
          uncertaintyReason: 'reason',
        ),
      ],
    );
    final result = localPrescriptionToReminderDraft('user-1', saved);
    expect(result.id, 'local-reminder-draft:rec-1:3');
    expect(result.extractionStatus, 'APPROVED');
    expect(result.createdAt, '2026-12-09T06:00:00.000Z');
    final medicine = result.medicines.single;
    expect(medicine.enabled, isFalse);
    expect(medicine.times, ['', ''], reason: 'clock times are never copied, only the number of doses');
    expect(medicine.timing, 'after food');
    expect(medicine.duration, isNull);
    expect(medicine.uncertaintyReason, 'reason');
  });

  group('which chat questions are about medicines (:249-305), answers from the PWA code in Node', () {
    test('adherence questions the phone answers itself, and dose decisions it leaves to Sehat Saathi', () {
      const cases = <(String, String?)>[
        ('Aaj ki kaunsi medicine pending hai?', 'PENDING'),
        ('Kal ki missed medicines dikhao.', 'MISSED'),
        ('Meri medicine lene ki streak kitni hai?', 'STREAK'),
        ('Maine galti se medicine taken mark kar di.', 'CORRECTION'),
        ('आज कौन सी मेडिसिन पेंडिंग है?', 'PENDING'),
        ('कल कौन सी दवाई मिस हुई?', 'MISSED'),
        ('Aaj ki pending medicine kya abhi le lu?', null),
        ('Should I take a missed dose now?', null),
        ('Can I double my pending medicine?', null),
        ('मेरी कल की दवाई मिस हुई थी, क्या करूँ?', null),
        ('Meri kal ki dawai miss ho gayi, kya karu?', null),
        ('Which medicine is pending today?', 'PENDING'),
        ('Show yesterday missed medicines', 'MISSED'),
        ('मैं लगातार कितने दिन से दवा ले रहा हूँ?', 'STREAK'),
        ('आज कौन सी दवाई बाकी है?', 'PENDING'),
        ('I missed my medicine', null),
        ('Mera BP kitna hai?', null),
      ];
      for (final (question, kind) in cases) {
        expect(classifyAdherenceQuestion(question), kind, reason: question);
      }
    });

    test('the route of a medicine question; only confirmed medicines count by name', () {
      final snapshot = MedicineReminderSnapshot(
        activePrescription: LocalPrescription(
          id: 'rec-1',
          processedAt: '2026-12-09T06:00:00.000Z',
          status: 'VERIFIED',
          verificationStatus: 'VERIFIED',
          activePlan: true,
          planRevision: 1,
          medicines: [
            LocalPrescriptionMedicine(
              id: 'm-1',
              medicineIndex: 0,
              medicineName: 'Telmisartan',
              dosageText: '40 mg',
              confirmed: true,
              requiresConfirmation: false,
            ),
            LocalPrescriptionMedicine(
              id: 'm-2',
              medicineIndex: 1,
              medicineName: 'Amlodipine',
              dosageText: '5 mg',
              confirmed: false,
              requiresConfirmation: true,
            ),
          ],
        ),
      );
      const cases = <(String, String)>[
        ('Mujhe Metformin kab leni hai?', 'PRESCRIPTION_FACT'),
        ('Should I double my dose?', 'MEDICATION_SAFETY'),
        ('dawa band kar du?', 'MEDICATION_SAFETY'),
        ('दो गोली ले लूँ?', 'MEDICATION_SAFETY'),
        ('reminder kab bajega?', 'REMINDER_QUERY'),
        ('रिमाइंडर बदलना है', 'REMINDER_QUERY'),
        ('Metformin kis liye hai?', 'MEDICINE_EDUCATION'),
        ('यह दवा किस लिए है?', 'MEDICINE_EDUCATION'),
        ('What is this tablet for?', 'MEDICINE_EDUCATION'),
        ('सुबह की दवा कौन सी है?', 'PRESCRIPTION_FACT'),
        ('Telmisartan ke baare mein batao', 'PRESCRIPTION_FACT'),
        ('Amlodipine ke baare mein batao', 'NONE'),
        ('Aaj mausam kaisa hai?', 'NONE'),
        ('BP kya hota hai?', 'NONE'),
        ('When should I take it?', 'PRESCRIPTION_FACT'),
      ];
      for (final (question, route) in cases) {
        expect(classifyPrescriptionMedicineQuery(question, snapshot), route, reason: question);
      }
    });

    test('short follow-ups after a prescription message', () {
      const cases = <(String, bool)>[
        ('aur ye?', true),
        ('isko kab?', false),
        ('thank you', false),
        ('it is fine', true),
        ('शाम को?', true),
        ('ok', false),
        ('इसे कब लूँ?', true),
      ];
      for (final (question, followUp) in cases) {
        expect(isPrescriptionMedicineFollowUp(question), followUp, reason: question);
      }
    });
  });
}
