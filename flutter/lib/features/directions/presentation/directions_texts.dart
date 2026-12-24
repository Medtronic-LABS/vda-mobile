import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

/// The directions screens' texts. Not in the PWA. Hindi first: short words, spoken style.
class DirectionsTexts {
  const DirectionsTexts._({
    required this.distanceFromHere,
    required this.showPrivate,
    required this.showGovernmentOnly,
    required this.otherHospitals,
    required this.phone,
    required this.away,
    required this.seeWay,
    required this.listen,
    required this.stop,
    required this.call,
    required this.call108,
    required this.loading,
    required this.failed,
    required this.retry,
    required this.fromAddress,
    required this.approximate,
    required this.government,
    required this.nearestToYou,
    required this.allHospitals,
    required this.nearestTitles,
    required this.speechFailed,
  });

  /// The village came from the phone's location (not in the PWA).
  final String Function(String village) distanceFromHere;

  final String showPrivate;

  /// The private-hospitals button once they are shown: back to government ones only.
  final String showGovernmentOnly;

  /// The district list's heading when the nearest centres above are left out of it.
  final String otherHospitals;

  final String phone;

  /// What a card's "सुनें" says after the place: "3 किलोमीटर दूर".
  final String Function(String distance) away;
  final String seeWay;
  final String listen;
  final String stop;
  final String call;
  final String call108;
  final String loading;
  final String failed;
  final String retry;
  final String fromAddress;
  final String approximate;
  final String government;
  final String nearestToYou;
  final String allHospitals;
  final Map<DirectionsNeed, String> nearestTitles;

  final String speechFailed;

  static DirectionsTexts of(String lang) => lang == 'hi' ? hindi : english;

  static final hindi = DirectionsTexts._(
    distanceFromHere: (village) => '$village से दूरी (आपकी लोकेशन)',
    showPrivate: 'निजी (प्राइवेट) अस्पताल भी दिखाएँ',
    showGovernmentOnly: 'सिर्फ़ सरकारी अस्पताल दिखाएँ',
    otherHospitals: 'ज़िले के बाकी अस्पताल',
    phone: 'फ़ोन',
    away: (distance) => '$distance दूर',
    seeWay: 'रास्ता देखें',
    listen: 'सुनें',
    stop: 'आवाज रोकें',
    call: 'कॉल करें',
    call108: '108 पर कॉल करें',
    loading: 'रास्ता तैयार हो रहा है…',
    failed: 'रास्ता अभी नहीं मिल पाया।',
    retry: 'फिर कोशिश करें',
    fromAddress: 'पते से',
    approximate: 'लगभग',
    government: 'सरकारी',
    nearestToYou: 'आपके सबसे पास',
    allHospitals: 'ज़िले के सभी अस्पताल',
    nearestTitles: const {
      DirectionsNeed.routine: 'सबसे पास का सरकारी स्वास्थ्य केंद्र',
      DirectionsNeed.doctor: 'सबसे पास का डॉक्टर वाला केंद्र',
      DirectionsNeed.hospital: 'सबसे पास का सरकारी अस्पताल',
      DirectionsNeed.emergency: 'सबसे पास का सरकारी अस्पताल',
    },
    speechFailed: 'आवाज़ चलाने में समस्या हुई। आप जवाब पढ़ सकते हैं।',
  );

  static final english = DirectionsTexts._(
    distanceFromHere: (village) => 'Distance from $village (your location)',
    showPrivate: 'Show private hospitals too',
    showGovernmentOnly: 'Show government hospitals only',
    otherHospitals: 'Other hospitals in the district',
    phone: 'Phone',
    away: (distance) => '$distance away',
    seeWay: 'See the way',
    listen: 'Listen',
    stop: 'Stop',
    call: 'Call',
    call108: 'Call 108',
    loading: 'Getting the way…',
    failed: 'Could not get the way right now.',
    retry: 'Try again',
    fromAddress: 'from address',
    approximate: 'approx.',
    government: 'Government',
    nearestToYou: 'Nearest to you',
    allHospitals: 'All hospitals in the district',
    nearestTitles: const {
      DirectionsNeed.routine: 'Nearest government health centre',
      DirectionsNeed.doctor: 'Nearest centre with a doctor',
      DirectionsNeed.hospital: 'Nearest government hospital',
      DirectionsNeed.emergency: 'Nearest government hospital',
    },
    speechFailed: 'Voice playback is unavailable. You can still read the answer.',
  );
}
