import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

/// The Medicines screens' texts, Hindi and English saying the same thing.
///
/// DRAFT: new wording for the server's plan (28 Dec 2026), reusing the app's earlier words where they fit (ले ली,
/// नहीं ली, बाद में, सुबह, दोपहर, रात). It needs Dr. Garima's sign-off. Kept in this one file so wording changes need
/// no other change.
class MedicinesTexts {
  const MedicinesTexts._({
    required this.hi,
    required this.title,
    required this.today,
    required this.taken,
    required this.notTaken,
    required this.later,
    required this.dueNow,
    required this.sending,
    required this.noMedicinesToday,
    required this.allTaken,
    required this.myMedicines,
    required this.whenNeeded,
    required this.whenNeededNote,
    required this.weekly,
    required this.checkedBy,
    required this.sendNewPrescription,
    required this.loading,
    required this.loadFailed,
    required this.tryAgain,
    required this.noPlan,
    required this.needsTimesTitle,
    required this.needsTimesBody,
    required this.chooseTimes,
    required this.changeTimes,
    required this.timesTitle,
    required this.timesIntro,
    required this.otherTime,
    required this.save,
    required this.saving,
    required this.back,
    required this.timesSaved,
    required this.visitTitle,
    required this.testTitle,
    required this.upcoming,
    required this.didYouGo,
    required this.yes,
    required this.no,
    required this.dueToday,
    required this.seeMedicines,
  });

  final bool hi;
  final String title;
  final String today;
  final String taken;
  final String notTaken;
  final String later;
  final String dueNow;
  final String sending;
  final String noMedicinesToday;
  final String allTaken;
  final String myMedicines;
  final String whenNeeded;
  final String whenNeededNote;
  final String weekly;
  final String checkedBy;
  final String sendNewPrescription;
  final String loading;
  final String loadFailed;
  final String tryAgain;
  final String noPlan;
  final String needsTimesTitle;
  final String needsTimesBody;
  final String chooseTimes;
  final String changeTimes;
  final String timesTitle;
  final String timesIntro;
  final String otherTime;
  final String save;
  final String saving;
  final String back;
  final String timesSaved;
  final String visitTitle;
  final String testTitle;
  final String upcoming;
  final String didYouGo;
  final String yes;
  final String no;
  final String dueToday;
  final String seeMedicines;

  String slot(DoseSlot slot) => switch (slot) {
    DoseSlot.morning => hi ? 'सुबह' : 'Morning',
    DoseSlot.afternoon => hi ? 'दोपहर' : 'Afternoon',
    DoseSlot.night => hi ? 'रात' : 'Night',
    DoseSlot.any => hi ? 'दिन में एक बार' : 'Once a day',
  };

  /// "सुबह · 8:00" / "Morning · 8:00 AM".
  String slotAt(DoseSlot slot, String time) => '${this.slot(slot)} · ${clock(time)}';

  /// "8:00" in Hindi (the time of day is said beside it), "8:00 AM" in English. The text as given when it is not
  /// a "HH:MM" time.
  String clock(String time) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time);
    if (match == null) return time;
    final hour = int.parse(match.group(1)!);
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return hi ? '$hour12:${match.group(2)}' : '$hour12:${match.group(2)} ${hour < 12 ? 'AM' : 'PM'}';
  }

  /// How much to take: "1 गोली", "½ गोली", "5 ml", "2 बूँद" / "1 tablet", "½ tablet", "2 drops".
  /// Empty for an unknown unit taken once.
  String dose(double amount, String? unit) {
    final n = amountText(amount);
    final one = amount <= 1;
    return switch (unit) {
      'tablet' => hi ? '$n गोली' : '$n ${one ? 'tablet' : 'tablets'}',
      'ml' => '$n ml',
      'puff' => hi ? '$n पफ़' : '$n ${one ? 'puff' : 'puffs'}',
      'drop' => hi ? '$n बूँद' : '$n ${one ? 'drop' : 'drops'}',
      'application' => hi ? (amount == 1 ? 'लगाएँ' : '$n बार लगाएँ') : (amount == 1 ? 'Apply' : 'Apply $n times'),
      'rinse' => hi ? (amount == 1 ? 'कुल्ला करें' : '$n बार कुल्ला करें') : (amount == 1 ? 'Rinse' : 'Rinse $n times'),
      'tsp' => hi ? '$n छोटा चम्मच' : '$n ${one ? 'teaspoon' : 'teaspoons'}',
      'unit' => hi ? '$n यूनिट' : '$n ${one ? 'unit' : 'units'}',
      _ => amount == 1 ? '' : n,
    };
  }

  /// "Amlodipine 5 mg": the strength after the name, unless the name already says it.
  static String nameWithStrength(String name, String? strength) {
    if (strength == null) return name;
    String squeeze(String text) => text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    return squeeze(name).contains(squeeze(strength)) ? name : '$name $strength';
  }

  /// 0.5 -> "½", 1.5 -> "1½", 2 -> "2", 2.25 -> "2.25".
  static String amountText(double amount) {
    final whole = amount.truncate();
    final rest = amount - whole;
    if (rest == 0) return '$whole';
    if (rest == 0.5) return whole == 0 ? '½' : '$whole½';
    return amount.toString();
  }

  /// When to take it with food; null when the card does not say.
  String? food(String? food) => switch (food) {
    'before' => hi ? 'खाने से पहले' : 'Before food',
    'after' => hi ? 'खाने के बाद' : 'After food',
    'with' => hi ? 'खाने के साथ' : 'With food',
    'before_breakfast' => hi ? 'नाश्ते से पहले' : 'Before breakfast',
    _ => null,
  };

  /// "12/01 तक" / "Until 12/01".
  String until(String day) => hi ? '${shortDate(day)} तक' : 'Until ${shortDate(day)}';

  /// "30/12" for "2026-12-30".
  static String shortDate(String day) {
    final parts = day.split('-');
    return parts.length == 3 ? '${parts[2]}/${parts[1]}' : day;
  }

  /// "तारीख: 30/12" / "Date: 30/12", or "आज" / "Today" on the day itself.
  String visitDate(String dueDate, String today) =>
      dueDate == today ? dueToday : (hi ? 'तारीख: ${shortDate(dueDate)}' : 'Date: ${shortDate(dueDate)}');

  String response(DoseResponse response) => switch (response) {
    DoseResponse.taken => taken,
    DoseResponse.notTaken => notTaken,
    DoseResponse.later => later,
  };

  String failure(MedicinesFailure failure) => switch (failure) {
    MedicinesFailure.network =>
      hi
          ? 'जवाब नहीं भेजा जा सका। इंटरनेट देखकर फिर से दबाएँ।'
          : 'Your answer could not be sent. Check the internet and tap again.',
    MedicinesFailure.refused => hi ? 'यह जवाब अब नहीं बदला जा सकता।' : 'This answer can no longer be changed.',
    MedicinesFailure.gone =>
      hi ? 'आपकी दवाइयों की सूची बदल गई है। नई सूची देखें।' : 'Your medicine list has changed. See the new list.',
    MedicinesFailure.signIn => hi ? 'कृपया फिर से साइन इन करें।' : 'Please sign in again.',
    MedicinesFailure.unavailable =>
      hi
          ? 'अभी जवाब नहीं भेजा जा सका। थोड़ी देर बाद फिर कोशिश करें।'
          : 'Your answer could not be sent now. Please try again in a while.',
  };

  /// Why the reminder times were not saved.
  String timesFailure(MedicinesFailure failure) => switch (failure) {
    MedicinesFailure.network =>
      hi
          ? 'समय सेव नहीं हुआ। इंटरनेट देखकर फिर कोशिश करें।'
          : 'The times were not saved. Check the internet and try again.',
    _ =>
      hi
          ? 'समय अभी सेव नहीं हो सका। थोड़ी देर बाद फिर कोशिश करें।'
          : 'The times could not be saved now. Please try again later.',
  };

  static const _hi = MedicinesTexts._(
    hi: true,
    title: 'मेरी दवाइयाँ',
    today: 'आज',
    taken: 'ले ली',
    notTaken: 'नहीं ली',
    later: 'बाद में',
    dueNow: 'अभी लेने का समय',
    sending: 'भेजा जा रहा है…',
    noMedicinesToday: 'आज कोई दवा नहीं है।',
    allTaken: 'आज की सभी दवाइयाँ ले ली गई हैं।',
    myMedicines: 'मेरी दवाइयों की सूची',
    whenNeeded: 'ज़रूरत पड़ने पर',
    whenNeededNote: 'इन्हें तभी लें जब ज़रूरत हो। इनका रिमाइंडर नहीं आएगा।',
    weekly: 'हफ़्ते में एक बार',
    checkedBy: 'ANM ने जाँचा हुआ पर्चा',
    sendNewPrescription: 'नया पर्चा भेजें',
    loading: 'दवाइयाँ लाई जा रही हैं…',
    loadFailed: 'दवाइयाँ अभी नहीं दिख सकीं। इंटरनेट देखकर फिर कोशिश करें।',
    tryAgain: 'फिर कोशिश करें',
    noPlan: 'आपकी दवाइयों की सूची अभी नहीं मिली। थोड़ी देर बाद फिर देखें।',
    needsTimesTitle: 'अपने रिमाइंडर का समय चुनें',
    needsTimesBody: 'अभी हम इन समय पर याद दिलाएँगे:',
    chooseTimes: 'समय चुनें',
    changeTimes: 'रिमाइंडर का समय बदलें',
    timesTitle: 'रिमाइंडर का समय',
    timesIntro: 'जिस समय आप दवा लेते हैं, वह समय चुनें। उसी समय याद दिलाया जाएगा।',
    otherTime: 'दूसरा समय',
    save: 'सेव करें',
    saving: 'सेव हो रहा है…',
    back: 'वापस',
    timesSaved: 'रिमाइंडर का समय सेव हो गया।',
    visitTitle: 'डॉक्टर को दिखाने जाना है',
    testTitle: 'जाँच करवानी है',
    upcoming: 'आगे की तारीखें',
    didYouGo: 'क्या आप डॉक्टर को दिखाने गए?',
    yes: 'हाँ',
    no: 'नहीं',
    dueToday: 'आज',
    seeMedicines: 'सभी दवाइयाँ देखें',
  );

  static const _en = MedicinesTexts._(
    hi: false,
    title: 'My medicines',
    today: 'Today',
    taken: 'Taken',
    notTaken: 'Not taken',
    later: 'Later',
    dueNow: 'Time to take now',
    sending: 'Sending…',
    noMedicinesToday: 'No medicines today.',
    allTaken: 'All of today\'s medicines are taken.',
    myMedicines: 'My medicine list',
    whenNeeded: 'Only when needed',
    whenNeededNote: 'Take these only when needed. There is no reminder for them.',
    weekly: 'Once a week',
    checkedBy: 'Prescription checked by your ANM',
    sendNewPrescription: 'Send a new prescription',
    loading: 'Loading your medicines…',
    loadFailed: 'Your medicines could not be loaded. Check the internet and try again.',
    tryAgain: 'Try again',
    noPlan: 'Your medicine list was not found yet. Please check again in a while.',
    needsTimesTitle: 'Choose your reminder times',
    needsTimesBody: 'For now, reminders come at:',
    chooseTimes: 'Choose times',
    changeTimes: 'Change reminder times',
    timesTitle: 'Reminder times',
    timesIntro: 'Choose the time you take your medicines. The reminder comes at that time.',
    otherTime: 'Other time',
    save: 'Save',
    saving: 'Saving…',
    back: 'Back',
    timesSaved: 'Reminder times saved.',
    visitTitle: 'Doctor visit',
    testTitle: 'Tests to get done',
    upcoming: 'Coming dates',
    didYouGo: 'Did you go for your doctor visit?',
    yes: 'Yes',
    no: 'No',
    dueToday: 'Today',
    seeMedicines: 'See all medicines',
  );
}

MedicinesTexts medicinesTextsFor(String lang) => lang == 'en' ? MedicinesTexts._en : MedicinesTexts._hi;
