import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/medicines/application/medicine_questions.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  group('which questions the app answers itself (the earlier app\'s patterns)', () {
    test('pending, missed, streak and correction questions, in English, Hinglish and Hindi', () {
      expect(classifyMedicineQuestion('Which medicine is pending today?'), MedicineQuestion.pending);
      expect(classifyMedicineQuestion('Aaj ki kaunsi medicine baaki hai?'), MedicineQuestion.pending);
      expect(classifyMedicineQuestion('आज कौन सी दवा बाकी है?'), MedicineQuestion.pending);
      expect(classifyMedicineQuestion('Show the medicine I missed yesterday'), MedicineQuestion.missed);
      expect(classifyMedicineQuestion('कल कौन सी दवा छूट गई?'), MedicineQuestion.missed);
      expect(classifyMedicineQuestion('What is my streak?'), MedicineQuestion.streak);
      expect(classifyMedicineQuestion('By mistake I marked it taken'), MedicineQuestion.correction);
      expect(classifyMedicineQuestion('गलती से ले ली दबा दिया'), MedicineQuestion.correction);
    });

    test('a question about what to do with a dose always goes to Sehat Saathi', () {
      expect(classifyMedicineQuestion('Should I take my pending medicine now?'), isNull);
      expect(classifyMedicineQuestion('I missed my dose, should I take double the dose?'), isNull);
      expect(classifyMedicineQuestion('Can I stop the medicine I missed yesterday?'), isNull);
      expect(classifyMedicineQuestion('क्या मैं बाकी दवा अभी ले लूं?'), isNull);
    });

    test('the chat\'s "my medication schedule" and other "when do I take my medicines?" questions', () {
      expect(classifyMedicineQuestion('My medication schedule'), MedicineQuestion.schedule);
      expect(classifyMedicineQuestion('मेरी दवाइयों का समय'), MedicineQuestion.schedule);
      expect(classifyMedicineQuestion('दवा कब लेनी है?'), MedicineQuestion.schedule);
      expect(classifyMedicineQuestion('meri dawai ka samay batao'), MedicineQuestion.schedule);
      expect(classifyMedicineQuestion('What are my medicine timings?'), MedicineQuestion.schedule);
      expect(classifyMedicineQuestion('When should I take my medicine?'), isNull, reason: 'a dose decision');
      expect(classifyMedicineQuestion('Which medicine is pending now?'), MedicineQuestion.pending);
    });

    test('other questions, medicine ones included, go to Sehat Saathi', () {
      expect(classifyMedicineQuestion('Metformin kab leni hai?'), isNull);
      expect(classifyMedicineQuestion('Pending work for tomorrow'), isNull, reason: 'no medicine word');
      expect(classifyMedicineQuestion('Nearest hospital'), isNull);
      expect(classifyMedicineQuestion('What time does the hospital open?'), isNull, reason: 'no medicine word');
    });
  });

  group('"my medication schedule" from the server\'s plan', () {
    String schedule({String lang = 'en', String query = 'My medication schedule', MedicinePlan? plan}) =>
        answerMedicineQuestion(MedicineQuestion.schedule, query, lang: lang, plan: plan, today: null);

    test('every time of day with its time and medicines, then the ones taken only when needed', () {
      expect(
        schedule(plan: samplePlan()),
        'Your medicine times: Morning 8:00 AM — Amlodipine 5 mg (1 tablet), '
        'Metformin 500 mg (1 tablet, after food, until 26/01); '
        'Night 9:00 PM — Metformin 500 mg (½ tablet, after food, until 26/01). '
        'When needed: Paracetamol 500 mg.',
      );
      expect(
        schedule(lang: 'hi', query: 'मेरी दवाइयों का समय', plan: samplePlan()),
        'आपकी दवाइयों का समय: सुबह 8:00 — Amlodipine 5 mg (1 गोली), '
        'Metformin 500 mg (1 गोली, खाने के बाद, 26/01 तक); '
        'रात 9:00 — Metformin 500 mg (½ गोली, खाने के बाद, 26/01 तक)। '
        'ज़रूरत पड़ने पर: Paracetamol 500 mg।',
      );
    });

    test('the patient\'s own reminder time is used, and a weekly medicine says so', () {
      const plan = MedicinePlan(
        prescriptionId: 4,
        medicines: [
          PlanMedicine(lineId: 1, name: 'Vitamin D3', slots: {DoseSlot.morning: 1}, unit: 'other', weekly: true),
        ],
        times: {DoseSlot.morning: '07:15'},
        timesChosen: {DoseSlot.morning},
      );
      expect(schedule(plan: plan), 'Your medicine times: Morning 7:15 AM — Vitamin D3 (once a week).');
    });

    test('no list yet, an empty list, or nothing loaded', () {
      expect(schedule(plan: const MedicinePlan()), startsWith('You have no medicine list yet.'));
      expect(schedule(plan: const MedicinePlan(prescriptionId: 4)), 'There are no medicines on your list.');
      expect(schedule(), 'Your medicines could not be loaded now. Please check Medicines in a while.');
      expect(schedule(query: 'meri dawai ka samay'), startsWith('अभी आपकी दवाइयों की जानकारी नहीं मिल सकी।'));
    });
  });

  group('"which medicine is pending?" from the server\'s Today view', () {
    String pending({
      String lang = 'en',
      String query = 'Which medicine is pending?',
      MedicinePlan? plan,
      MedicinesToday? today,
    }) => answerMedicineQuestion(MedicineQuestion.pending, query, lang: lang, plan: plan, today: today);

    test('lists each time of day not taken yet, with the medicines still to take', () {
      expect(
        pending(plan: samplePlan(), today: sampleToday()),
        'Medicines left today: Morning 8:00 AM — Amlodipine 5 mg, Metformin 500 mg; '
        'Night 9:00 PM — Metformin 500 mg. After taking them, tap “Taken” in Medicines.',
      );
    });

    test('a time already taken is left out; all taken says so', () {
      expect(
        pending(
          lang: 'hi',
          plan: samplePlan(),
          today: sampleToday(morning: DoseResponse.taken),
        ),
        'आज की बाकी दवाइयाँ: रात 9:00 — Metformin 500 mg। दवा लेने के बाद दवाइयाँ टैब में “ले ली” दबाएँ।',
      );
      final allTaken = MedicinesToday(
        day: '2026-12-28',
        doses: [
          for (final dose in sampleToday(morning: DoseResponse.taken).doses)
            TodayDose(
              lineId: dose.lineId,
              name: dose.name,
              slot: dose.slot,
              time: dose.time,
              response: DoseResponse.taken,
            ),
        ],
      );
      expect(pending(plan: samplePlan(), today: allTaken), 'All of today\'s medicines are taken.');
    });

    test('"later" and "not taken" still count as left to take', () {
      final text = pending(
        plan: samplePlan(),
        today: sampleToday(morning: DoseResponse.later),
      );
      expect(text, startsWith('Medicines left today: Morning 8:00 AM — Amlodipine 5 mg, Metformin 500 mg;'));
    });

    test('no medicines today, no list yet, or nothing loaded', () {
      expect(
        pending(
          plan: samplePlan(),
          today: const MedicinesToday(day: '2026-12-28'),
        ),
        'No medicines today.',
      );
      expect(
        pending(
          plan: const MedicinePlan(),
          today: const MedicinesToday(day: '2026-12-28'),
        ),
        'You have no medicine list yet.',
      );
      expect(pending(), 'Your medicines could not be loaded now. Please check Medicines in a while.');
    });

    test('a Hindi or Hinglish question gets Hindi even in the English app', () {
      expect(pending(query: 'meri dawai baaki hai?'), startsWith('अभी आपकी दवाइयों की जानकारी नहीं मिल सकी।'));
    });
  });

  test('the other answers change nothing and point to the Medicines tab', () {
    String answer(MedicineQuestion question, String query) =>
        answerMedicineQuestion(question, query, lang: 'en', plan: null, today: null);
    expect(
      answer(MedicineQuestion.correction, 'by mistake marked taken'),
      'In Medicines, tap “Not taken” for that time of day. I have not changed anything.',
    );
    expect(
      answer(MedicineQuestion.correction, 'yesterday by mistake marked taken'),
      'Yesterday\'s answer cannot be changed in the app yet. I have not changed anything.',
    );
    expect(
      answer(MedicineQuestion.streak, 'streak'),
      'The app does not count a streak yet. See today\'s medicines in Medicines.',
    );
    expect(
      answer(MedicineQuestion.missed, 'which medicine missed'),
      'Yesterday\'s record is not shown in the app yet. See today\'s medicines in Medicines.',
    );
  });
}
