/// The Medicines tab's texts. Copied from the PWA (RemindersTab.tsx:57-145, 244-279) unless marked NEW DESIGN
/// (see parity/design_deviations.md).
class MedicinesTexts {
  const MedicinesTexts._({
    required this.hi,
    required this.title,
    required this.uploadRx,
    required this.configureReminders,
    required this.verifiedPrescription,
    required this.verifiedNoReminders,
    required this.pendingVerification,
    required this.verificationPending,
    required this.rejectedTitle,
    required this.resubmitTitle,
    required this.rejectedFallback,
    required this.resubmitFallback,
    required this.rejectedGuidance,
    required this.resubmitGuidance,
    required this.submitAgain,
    required this.todayProgress,
    required this.remindersCompleted,
    required this.streakDays,
    required this.notificationsOff,
    required this.notificationsUnavailable,
    required this.enableNotifications,
    required this.noReminders,
    required this.noRemindersSub,
    required this.clearAll,
    required this.confirmClear,
    required this.taken,
    required this.notTaken,
    required this.later,
    required this.pendingTitle,
    required this.pendingStatus,
    required this.pendingUnclear,
    required this.medicinesLabel,
    required this.testsLabel,
    required this.unclearMedicine,
    required this.unclearTest,
    required this.nothingRead,
    required this.aiDisclaimer,
    required this.remove,
    required this.reminderOff,
    required this.nextDose,
    required this.thisWeek,
    required this.today,
    required this.periods,
    required this.weekdays,
  });

  final bool hi;
  final String title;
  final String uploadRx;
  final String configureReminders;
  final String verifiedPrescription;
  final String verifiedNoReminders;
  final String pendingVerification;
  final String verificationPending;
  final String rejectedTitle;
  final String resubmitTitle;
  final String rejectedFallback;
  final String resubmitFallback;
  final String rejectedGuidance;
  final String resubmitGuidance;
  final String submitAgain;
  final String todayProgress;
  final String remindersCompleted;
  final String streakDays;
  final String notificationsOff;
  final String notificationsUnavailable;
  final String enableNotifications;
  final String noReminders;
  final String noRemindersSub;
  final String clearAll;
  final String confirmClear;

  /// The dose buttons (RemindersTab.tsx:142-145).
  final String taken;
  final String notTaken;
  final String later;

  /// The pending-extraction card (RemindersTab.tsx:244-279). The PWA picks these with `lang === 'hi'`.
  final String pendingTitle;
  final String pendingStatus;
  final String pendingUnclear;
  final String medicinesLabel;
  final String testsLabel;
  final String unclearMedicine;
  final String unclearTest;
  final String nothingRead;
  final String aiDisclaimer;

  /// From the reminders screen (MedicineRemindersModal.tsx): "हटाएँ" and "बंद".
  final String remove;
  final String reminderOff;

  /// NEW DESIGN texts.
  final String nextDose;
  final String thisWeek;
  final String today;

  /// NEW DESIGN: morning, afternoon, evening, night (Gaps 4 row 28: the right word for each time).
  final List<String> periods;

  /// NEW DESIGN: Monday first, as `DateTime.weekday` counts.
  final List<String> weekdays;

  /// The PWA shows this English text in both languages (RemindersTab.tsx:405). Copied.
  static const asPrescribed = 'As prescribed';
}

const _hi = MedicinesTexts._(
  hi: true,
  title: 'मेरी दवाइयां व रिमाइंडर',
  uploadRx: 'पर्ची अपलोड करें',
  configureReminders: 'रिमाइंडर समय चुनें',
  verifiedPrescription: 'स्वास्थ्यकर्मी द्वारा सत्यापित दवाइयाँ',
  verifiedNoReminders: 'इन दवाइयों के लिए रिमाइंडर समय अभी नहीं चुना गया है।',
  pendingVerification:
      'आपकी पर्ची स्वास्थ्यकर्मी की जाँच में है। सत्यापन के बाद दवाइयाँ और रिमाइंडर विकल्प यहाँ दिखेंगे।',
  verificationPending: 'जाँच जारी है',
  rejectedTitle: 'पर्ची स्वीकार नहीं हुई',
  resubmitTitle: 'पर्ची की साफ़ फोटो चाहिए',
  rejectedFallback: 'स्वास्थ्यकर्मी इस पर्ची को सत्यापित नहीं कर पाए।',
  resubmitFallback: 'स्वास्थ्यकर्मी को पर्ची की साफ़ फोटो या PDF चाहिए।',
  rejectedGuidance:
      'कारण समझने के लिए स्वास्थ्यकर्मी से संपर्क करें। सही या नई पर्ची हो तो उसे दोबारा अपलोड कर सकते हैं।',
  resubmitGuidance: 'पर्ची को अच्छी रोशनी में पूरा और साफ़ दिखाते हुए नई फोटो या PDF अपलोड करें।',
  submitAgain: 'दूसरी पर्ची अपलोड करें',
  todayProgress: 'आज की दवा प्रगति',
  remindersCompleted: 'दवाएँ लेने की पुष्टि',
  streakDays: 'दिन का अटूट नियम',
  notificationsOff: 'नोटिफिकेशन बंद हैं। समय पर अलर्ट पाने के लिए अनुमति दें।',
  notificationsUnavailable:
      'इस ब्राउज़र में डिवाइस नोटिफिकेशन शेड्यूल नहीं किए जा सकते। समय पर फोन अलर्ट के लिए Android ऐप का उपयोग करें।',
  enableNotifications: 'नोटिफिकेशन चालू करें',
  noReminders: 'अभी कोई दवा रिमाइंडर नहीं है।',
  noRemindersSub: 'डॉक्टर का पर्चा अपलोड करें या अपनी दवाइयां जोड़ें।',
  clearAll: 'सभी रिमाइंडर हटाएं',
  confirmClear: 'क्या आप वाकई सभी रिमाइंडर हटाना चाहते हैं?',
  taken: 'ले ली',
  notTaken: 'नहीं ली',
  later: 'बाद में',
  pendingTitle: 'आपकी नई पर्ची से मिली जानकारी',
  pendingStatus: 'सत्यापन बाकी है',
  pendingUnclear: 'कुछ लिखावट साफ़ नहीं है। नीचे दी गई जानकारी की स्वास्थ्यकर्मी जाँच करेंगे।',
  medicinesLabel: 'दवाइयाँ',
  testsLabel: 'जाँच',
  unclearMedicine: 'यह जानकारी स्पष्ट नहीं है',
  unclearTest: ' — स्पष्ट नहीं',
  nothingRead: 'अभी कोई दवा या जाँच स्पष्ट रूप से नहीं पढ़ी जा सकी।',
  aiDisclaimer: 'यह जानकारी AI ने आपकी अपलोड की हुई पर्ची से निकाली है। यह अभी स्वास्थ्यकर्मी द्वारा सत्यापित नहीं है। सत्यापन के बाद ही इस पर्ची से दवा रिमाइंडर शुरू किए जा सकते हैं।',
  remove: 'हटाएँ',
  reminderOff: 'बंद',
  nextDose: 'अगली खुराक',
  thisWeek: 'इस हफ़्ते',
  today: 'आज',
  periods: ['सुबह', 'दोपहर', 'शाम', 'रात'],
  weekdays: ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि', 'रवि'],
);

const _en = MedicinesTexts._(
  hi: false,
  title: 'My Medicines & Reminders',
  uploadRx: 'Upload Prescription',
  configureReminders: 'Choose reminder times',
  verifiedPrescription: 'Medicines verified by a health worker',
  verifiedNoReminders: 'Reminder times have not been selected for these medicines yet.',
  pendingVerification: 'Your prescription is awaiting health-worker verification. Medicines and reminder options will appear here after verification.',
  verificationPending: 'Verification pending',
  rejectedTitle: 'Prescription not accepted',
  resubmitTitle: 'A clearer prescription is needed',
  rejectedFallback: 'The health worker could not verify this prescription.',
  resubmitFallback: 'The health worker needs a clearer photo or PDF of the prescription.',
  rejectedGuidance: 'Contact the health worker if you need help understanding the decision. You may upload a correct or new prescription.',
  resubmitGuidance: 'Upload a new photo or PDF showing the complete prescription clearly in good light.',
  submitAgain: 'Upload another prescription',
  todayProgress: "Today's Medicine Adherence",
  remindersCompleted: 'doses marked taken',
  streakDays: 'day adherence streak',
  notificationsOff: 'Notifications are off. Enable them for timely reminders.',
  notificationsUnavailable:
      'This browser cannot schedule device notifications. Use the Android app for timed phone alerts.',
  enableNotifications: 'Enable Notifications',
  noReminders: 'No active medicine reminders.',
  noRemindersSub: 'Upload a prescription or add your medications to begin.',
  clearAll: 'Clear All Reminders',
  confirmClear: 'Are you sure you want to delete all local reminders?',
  taken: 'Taken',
  notTaken: 'Not taken',
  later: 'Later',
  pendingTitle: 'Information found in your new prescription',
  pendingStatus: 'Verification pending',
  pendingUnclear: 'Some extracted information is unclear and needs health-worker review.',
  medicinesLabel: 'Medicines',
  testsLabel: 'Tests',
  unclearMedicine: 'This detail is unclear',
  unclearTest: ' — unclear',
  nothingRead: 'No medicine or test could be read clearly yet.',
  aiDisclaimer: 'AI extracted this from your upload. A health worker has not verified it. Reminders for this prescription can start only after verification.',
  remove: 'Remove',
  reminderOff: 'Off',
  nextDose: 'Next dose',
  thisWeek: 'This week',
  today: 'Today',
  periods: ['Morning', 'Afternoon', 'Evening', 'Night'],
  weekdays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
);

/// Hindi unless the language is English (`toUiLang`, utils/i18n.ts:415).
MedicinesTexts medicinesTextsFor(String lang) => lang == 'en' ? _en : _hi;
