// Replies of the directions server for tests, taken from its real answers for Harphala (Ballabgarh block),
// with the road line shortened.
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

const harphala = DirectionsVillage(code: '63510', name: 'Harphala', nameHi: 'हरफला', block: 'Ballabgarh');

/// Where the phone is in Harphala (rounded, exact enough to find the village).
const harphalaPhone = RoundedPosition(28.351, 77.327, accuracyM: 20);

const sikri = DirectionsVillage(code: '63520', name: 'Sikri', nameHi: 'सीकरी', block: 'Ballabgarh');

Map<String, dynamic> centreJson({
  String id = 'FBD-083',
  String? pmjayId = 'HOSP6G02634',
  String name = 'Sub-Divisional Hospital Ballabgarh',
  String nameHi = 'बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल',
  String level = 'SDH',
  String ownership = 'PUBLIC',
  String? phone = '8168109296',
  double roadKm = 12.3,
  int minutes = 25,
  String distanceHi = '12 किमी',
  String timeHi = 'ऑटो से 25 मिनट',
}) => {
  'id': id,
  'pmjayId': pmjayId,
  'name': name,
  'nameHi': nameHi,
  'level': level,
  'kindHi': 'उप-मंडल अस्पताल',
  'ownership': ownership,
  'pmjay': pmjayId != null,
  'phone': phone,
  'pointConfidence': 'D',
  'roadKm': roadKm,
  'minutes': minutes,
  'mode': 'auto',
  'distanceHi': distanceHi,
  'distanceEn': '$roadKm km',
  'timeHi': timeHi,
  'timeEn': '$minutes min by auto',
};

Map<String, dynamic> answerJson({bool emergency = true, String? phone = '8168109296', bool line = true}) {
  final centre = centreJson(phone: phone);
  return {
    'status': 'ok',
    'need': emergency ? 'emergency' : 'hospital',
    'confidence': 'low',
    'textHi':
        '${emergency ? 'यह आपातकाल हो सकता है: अभी 108 पर फ़ोन करें, एम्बुलेंस बुलाएँ। ' : ''}'
        'आपके सबसे पास का सरकारी अस्पताल बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल है। यह हरफला से लगभग 12 किलोमीटर दूर है।',
    'textEn': 'Nearest government hospital: Sub-Divisional Hospital Ballabgarh, about 12.3 km by road from Harphala.',
    'emergency': emergency,
    'village': harphala.toJson(),
    'facility': {
      for (final key in ['id', 'pmjayId', 'name', 'nameHi', 'level', 'kindHi', 'ownership', 'pmjay', 'phone'])
        key: centre[key],
    },
    for (final key in ['roadKm', 'minutes', 'mode', 'distanceHi', 'distanceEn', 'timeHi', 'timeEn']) key: centre[key],
    'steps': [
      {'kind': 'start', 'hi': 'हरफला से निकलें', 'en': 'Start from Harphala'},
      {'kind': 'via', 'hi': 'सीकरी और कैलगांव होते हुए जाएँ', 'en': 'Go via Sikri and Kailgaon'},
      {
        'kind': 'road',
        'hi': 'ज़्यादातर नेशनल हाईवे 44 (दिल्ली-मथुरा रोड) से',
        'en': 'Mostly on NH 44 (Delhi-Mathura Road)',
      },
      {'kind': 'rail', 'hi': 'रेलवे लाइन का पुल पार करें', 'en': 'Cross a railway bridge/underpass'},
      {'kind': 'arrive', 'hi': 'पते के अनुसार दशहरा ग्राउंड के पास', 'en': 'Near Dashera Ground', 'source': 'address'},
    ],
    'note': {
      'hi': 'गेट की सही जगह अभी पक्की नहीं है: वहाँ पहुँचकर किसी से पूछ लें।',
      'en': 'The exact gate is not confirmed yet: ask someone when you get there.',
    },
    'start': {'lat': 28.27444, 'lon': 77.262863, 'nameHi': 'हरफला'},
    'end': {'lat': 28.337081, 'lon': 77.329121, 'approximate': true},
    'routeLine': line
        ? [
            [28.27444, 77.26298],
            [28.27747, 77.28627],
            [28.33767, 77.31597],
            [28.3396, 77.32484],
          ]
        : [],
    'alternatives': [
      centreJson(
        id: 'FBD-084',
        pmjayId: 'HOSP6G02631',
        name: 'BK Civil Hospital',
        nameHi: 'बी.के. सिविल अस्पताल',
        level: 'DH',
        roadKm: 17.5,
        minutes: 30,
        distanceHi: '18 किमी',
        timeHi: 'ऑटो से 30 मिनट',
      ),
    ],
  };
}

DirectionsAnswer harphalaAnswer({bool emergency = true, String? phone = '8168109296', bool line = true}) =>
    DirectionsAnswer.fromJson(answerJson(emergency: emergency, phone: phone, line: line));

/// The centres near Harphala, nearest first.
final harphalaNearby = NearbyCentres.fromJson({
  'facilities': [
    centreJson(
      id: 'FBD-072',
      pmjayId: 'HOSP6G178181',
      name: 'PHC Seekri',
      nameHi: 'सीकरी प्राथमिक स्वास्थ्य केंद्र',
      level: 'PHC',
      roadKm: 2.7,
      minutes: 10,
      distanceHi: 'ढाई किमी',
      timeHi: 'ऑटो से 10 मिनट',
    ),
    centreJson(),
    centreJson(
      id: 'FBD-084',
      pmjayId: 'HOSP6G02631',
      name: 'BK Civil Hospital',
      nameHi: 'बी.के. सिविल अस्पताल',
      level: 'DH',
      roadKm: 17.5,
      minutes: 30,
      distanceHi: '18 किमी',
      timeHi: 'ऑटो से 30 मिनट',
    ),
  ],
});

/// A reply of the directions agent (vda_directions/agent.py), for the centre on screen or another one.
Map<String, dynamic> agentJson({
  String status = 'ok',
  String hi = 'बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल का फ़ोन नंबर 81681 09296 है।',
  String en = 'Sub-Divisional Hospital Ballabgarh: phone 8168109296.',
  String topic = 'phone',
  String need = 'hospital',
  bool emergency = false,
  String? facilityId = 'FBD-083',
  Map<String, dynamic>? answer,
  String brain = 'rules',
  bool checked = true,
  String? speak,
}) => {
  'status': status,
  'question': 'इसका नंबर?',
  'understood': {
    'need': need,
    'topic': topic,
    'emergency': emergency,
    'signs': emergency ? ['सीने में दर्द'] : [],
    'private': false,
    'facilityId': facilityId,
    'villageCode': '63510',
  },
  'reply': {'hi': hi, 'en': en},
  if (speak != null) 'speak': {'hi': speak, 'en': en},
  'brain': brain,
  'answer': answer ?? (status == 'ok' ? answerJson(emergency: emergency) : null),
  'followUps': [
    {'hi': 'कब खुलता है?', 'en': 'When is it open?'},
    {'hi': 'कोई और पास में?', 'en': 'Anything else nearby?'},
  ],
  'trace': [
    {
      'kind': 'safety',
      'ok': !emergency,
      'hi': emergency ? 'आपातकाल के संकेत: सीने में दर्द → सबसे पहले 108' : 'सुरक्षा जाँच: आपातकाल के संकेत नहीं मिले',
      'en': 'Safety check',
    },
    {
      'kind': 'understand',
      'ok': true,
      'hi': 'समझा: अस्पताल · फ़ोन नंबर · गाँव हरफला',
      'en': 'Understood: hospital · phone',
    },
    {'kind': 'tool', 'ok': true, 'hi': 'केंद्र पहचाना → बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल', 'en': 'Centre named'},
    {
      'kind': 'check',
      'ok': checked,
      'hi': 'जवाब की हर जगह और संख्या हमारे अपने डेटा से है',
      'en': 'Every fact is from our data',
    },
  ],
};

/// The way to BK Civil Hospital: the agent's answer to "कोई और पास में?" or "BK Civil kaise jaun?".
Map<String, dynamic> bkAnswerJson() {
  final json = answerJson(emergency: false);
  return {
    ...json,
    'facility': {
      'id': 'FBD-084',
      'pmjayId': 'HOSP6G02631',
      'name': 'BK Civil Hospital',
      'nameHi': 'बी.के. सिविल अस्पताल',
      'level': 'DH',
      'kindHi': 'ज़िला अस्पताल',
      'ownership': 'PUBLIC',
      'pmjay': true,
      'phone': '9899692259',
    },
    'distanceHi': '18 किमी',
    'timeHi': 'ऑटो से 30 मिनट',
  };
}
