import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';

/// The medicine questions the app answers itself from the server's plan and Today view, with no call to Sehat
/// Saathi (the earlier app answered them from the reminders on the phone; PWA `classifyAdherenceQuestion`). Sehat
/// Saathi's chat cannot see the plan an ANM approved, so it would wrongly say there is none.
enum MedicineQuestion {
  /// "My medication schedule" (the chat's suggestion), "दवा कब लेनी है?": every medicine with its times.
  schedule,

  /// "Which medicine is still pending today?"
  pending,

  /// "Which medicine did I miss yesterday?"
  missed,

  /// "What is my streak?"
  streak,

  /// "I marked it taken by mistake."
  correction,
}

// The patterns are the earlier app's (copied from the PWA's chat), unchanged.
final _medicineQuestionPattern = RegExp(
  r'(?:\b(?:medicine|medicines|medication|dose|dosage|tablet|tablets|pill|pills|reminder|reminders|prescription|dawai|dava)\b|दवाई|दवाइ|दवा|मेडिसिन|औषधि|गोली|गोलियां|खुराक|पर्ची|टैबलेट|रिमाइंडर|(?:कब|समय|कितनी बार)\s*(?:लेना|लूं|लूँ|लें|खाना|दवा|गोली|टैबलेट|रिमाइंडर)|(?:सुबह|शाम|रात)\s*(?:की|को)?\s*(?:दवा|गोली|टैबलेट|रिमाइंडर))',
  caseSensitive: false,
);
final _unsafeMedicineActionPattern = RegExp(
  r'(?:\b(?:increase|decrease|stop|start|change|adjust|double)\b.{0,32}\b(?:dose|dosage|medicine|medication|pill)\b|\b(?:taking double|double the dose|stop taking)\b|दवा\s*(?:बढ़ाना|घटाना|बंद|बदलना|शुरू)|(?:डबल|दोगुनी)\s*(?:खुराक|dose)|(?:दो|2)\s*(?:गोली|tablet|tablets|pills?)|(?:dose|dawa|medicine|dosage|medication)\s+(?:increase|decrease|stop|start|change|adjust|double|kam|zyada|badhana|ghatana|band))',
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
final _schedulePattern = RegExp(
  r'\b(?:schedule|timings?|times?|when|routine|list|kab|samay|time\s*table)\b|समय|कब|टाइम|सूची|लिस्ट',
  caseSensitive: false,
);
final _missedPattern = RegExp(r'\b(?:miss(?:ed)?|skip(?:ped)?|bhool|chhoot)\b|छूट|भूल|मिस', caseSensitive: false);
final _missedListPattern = RegExp(
  r'\b(?:show|list|dikhao|kal|yesterday|which|kaunsi|konsi)\b|दिखाओ|कौनसी|कौन\s*सी|कल',
  caseSensitive: false,
);
final _hindiQuestion = RegExp(
  r'[\u0900-\u097f]|\b(?:meri|mera|maine|mujhe|kaunsi|dikhao|galti|kal)\b',
  caseSensitive: false,
);
final _yesterdayWord = RegExp(r'\b(?:yesterday|kal)\b|कल', caseSensitive: false);

/// Which medicine question the app answers itself. Null for every other question, and for any question that also
/// asks what to do about a dose ("should I take it now?", "can I double it?"): those go to Sehat Saathi.
MedicineQuestion? classifyMedicineQuestion(String query) {
  if (_unsafeMedicineActionPattern.hasMatch(query) || _doseDecisionPattern.hasMatch(query)) return null;
  if (_correctionPattern.hasMatch(query)) return MedicineQuestion.correction;
  if (_streakPattern.hasMatch(query)) return MedicineQuestion.streak;
  final medicine = _medicineQuestionPattern.hasMatch(query);
  if (medicine && _pendingPattern.hasMatch(query)) return MedicineQuestion.pending;
  if (medicine && _missedPattern.hasMatch(query) && _missedListPattern.hasMatch(query)) return MedicineQuestion.missed;
  if (medicine && _schedulePattern.hasMatch(query)) return MedicineQuestion.schedule;
  return null;
}

/// The app's answer. Hindi when the app is in Hindi or the question has a Hindi word. [today] and [plan] are the
/// server's latest (null when they could not be loaded).
///
/// DRAFT wording (28 Dec 2026), for Dr. Garima's sign-off.
String answerMedicineQuestion(
  MedicineQuestion question,
  String query, {
  required String lang,
  required MedicinePlan? plan,
  required MedicinesToday? today,
}) {
  final hi = lang == 'hi' || _hindiQuestion.hasMatch(query);
  switch (question) {
    case MedicineQuestion.schedule:
      if (plan == null) {
        return hi
            ? 'अभी आपकी दवाइयों की जानकारी नहीं मिल सकी। थोड़ी देर बाद दवाइयाँ टैब में देखें।'
            : 'Your medicines could not be loaded now. Please check Medicines in a while.';
      }
      if (!plan.approved) {
        return hi
            ? 'अभी आपकी कोई दवा सूची नहीं है। ANM या CHO के आपका पर्चा जाँचने के बाद दवाइयाँ यहाँ दिखेंगी।'
            : 'You have no medicine list yet. Your medicines show here after the ANM or CHO checks your prescription.';
      }
      return _schedule(plan, medicinesTextsFor(hi ? 'hi' : 'en'));
    case MedicineQuestion.correction:
      if (_yesterdayWord.hasMatch(query)) {
        return hi
            ? 'कल का जवाब ऐप से अभी नहीं बदला जा सकता। मैंने कुछ नहीं बदला है।'
            : 'Yesterday\'s answer cannot be changed in the app yet. I have not changed anything.';
      }
      return hi
          ? 'आज के उसी समय के लिए दवाइयाँ टैब में “नहीं ली” दबाएँ। मैंने कुछ नहीं बदला है।'
          : 'In Medicines, tap “Not taken” for that time of day. I have not changed anything.';
    case MedicineQuestion.streak:
      return hi
          ? 'ऐप अभी लगातार दिनों की गिनती नहीं दिखाता। आज की दवाइयाँ दवाइयाँ टैब में देखें।'
          : 'The app does not count a streak yet. See today\'s medicines in Medicines.';
    case MedicineQuestion.missed:
      return hi
          ? 'कल का रिकॉर्ड अभी ऐप में नहीं दिखता। आज की दवाइयाँ दवाइयाँ टैब में देखें।'
          : 'Yesterday\'s record is not shown in the app yet. See today\'s medicines in Medicines.';
    case MedicineQuestion.pending:
      if (plan == null || today == null) {
        return hi
            ? 'अभी आपकी दवाइयों की जानकारी नहीं मिल सकी। थोड़ी देर बाद दवाइयाँ टैब में देखें।'
            : 'Your medicines could not be loaded now. Please check Medicines in a while.';
      }
      if (!plan.approved) {
        return hi ? 'अभी आपकी कोई दवा सूची नहीं है।' : 'You have no medicine list yet.';
      }
      final slots = today.slots;
      if (slots.isEmpty) return hi ? 'आज कोई दवा नहीं है।' : 'No medicines today.';
      final left = [
        for (final slot in slots)
          if (!slot.taken) slot,
      ];
      if (left.isEmpty) return hi ? 'आज की सभी दवाइयाँ ले ली गई हैं।' : 'All of today\'s medicines are taken.';
      final texts = medicinesTextsFor(hi ? 'hi' : 'en');
      final lines = [
        for (final slot in left)
          '${texts.slot(slot.slot)} ${texts.clock(slot.time)} — '
              '${slot.doses.where((dose) => dose.response != DoseResponse.taken).map((dose) => MedicinesTexts.nameWithStrength(dose.name, dose.strength)).join(', ')}',
      ];
      return hi
          ? 'आज की बाकी दवाइयाँ: ${lines.join('; ')}। दवा लेने के बाद दवाइयाँ टैब में “ले ली” दबाएँ।'
          : 'Medicines left today: ${lines.join('; ')}. After taking them, tap “Taken” in Medicines.';
  }
}

/// "Morning 8:00 AM — Amlodipine 5 mg (1 tablet); Night 9:00 PM — …. When needed: Paracetamol 500 mg." Weekly
/// medicines and the last day are said beside the medicine; follow-ups are on the Medicines tab.
String _schedule(MedicinePlan plan, MedicinesTexts texts) {
  final hi = texts.hi;
  String medicineText(PlanMedicine medicine, double amount) {
    final details = [
      texts.dose(amount, medicine.unit),
      if (texts.food(medicine.food) case final String food) hi ? food : food.toLowerCase(),
      if (medicine.weekly) hi ? 'हफ़्ते में एक बार' : 'once a week',
      if (medicine.until case final String day) hi ? texts.until(day) : 'until ${MedicinesTexts.shortDate(day)}',
    ].where((part) => part.isNotEmpty).join(', ');
    final name = MedicinesTexts.nameWithStrength(medicine.name, medicine.strength);
    return details.isEmpty ? name : '$name ($details)';
  }

  final slots = [
    for (final slot in plan.usedSlots)
      '${[texts.slot(slot), if (plan.times[slot] case final String time) texts.clock(time)].join(' ')} — '
          '${plan.medicines.where((m) => m.slots.containsKey(slot)).map((m) => medicineText(m, m.slots[slot]!)).join(', ')}',
  ];
  final asNeeded = [
    for (final medicine in plan.asNeeded) MedicinesTexts.nameWithStrength(medicine.name, medicine.strength),
  ];
  final parts = [
    if (slots.isNotEmpty)
      hi ? 'आपकी दवाइयों का समय: ${slots.join('; ')}।' : 'Your medicine times: ${slots.join('; ')}.',
    if (asNeeded.isNotEmpty) hi ? 'ज़रूरत पड़ने पर: ${asNeeded.join(', ')}।' : 'When needed: ${asNeeded.join(', ')}.',
  ];
  if (parts.isEmpty) return hi ? 'आपकी सूची में कोई दवा नहीं है।' : 'There are no medicines on your list.';
  return parts.join(' ');
}
