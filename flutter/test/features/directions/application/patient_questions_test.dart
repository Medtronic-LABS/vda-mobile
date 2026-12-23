import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/application/place_reply.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

import '../directions_samples.dart';

/// The card under a chat reply, for questions the way patients in Ballabgarh ask them (23 Dec 2026: "hospitals near
/// by home?" and "open and close time of my near by hospital" got no card). English, Hinglish and Hindi, with their
/// spelling. Where a centre is, when it is open, how far, the way and its number get the card. What to answer and
/// what to send on (the doctor today, fees, beds, medicines, schemes, private hospitals) is the chat's, from the ASHA
/// guidelines: the question alone gets no card, and the card follows the chat's reply when it sends the patient to
/// the nearest doctor or centre. A question about health gets nothing.
void main() {
  const ballabgarh = DirectionsVillage(code: '63588', name: 'Ballabgarh', nameHi: 'बल्लभगढ़', block: 'Ballabgarh');
  final sdh = CentreTrip.fromJson(
    centreJson(id: 'FBD-083', name: 'SDH Ballabgarh', nameHi: 'बल्लभगढ़ उप-मंडल अस्पताल', roadKm: 0, minutes: 2),
  );
  final fru2 = CentreTrip.fromJson(
    centreJson(
      id: 'FRU-2',
      pmjayId: null,
      name: 'FRU-2 Sector 3',
      nameHi: 'एफआरयू-2 सेक्टर 3',
      level: 'CHC',
      roadKm: 2.1,
    ),
  );
  final chandawali = CentreTrip.fromJson(
    centreJson(
      id: 'SC-1',
      pmjayId: null,
      name: 'Sub-centre Chandawali',
      nameHi: 'चांदावली उप स्वास्थ्य केंद्र',
      level: 'SHC',
    ),
  );
  final fru1 = CentreTrip.fromJson(
    centreJson(
      id: 'FRU-1',
      pmjayId: null,
      name: 'FRU-1 Sector 30',
      nameHi: 'एफआरयू-1 सेक्टर 30',
      level: 'CHC',
      roadKm: 9,
    ),
  );
  final bk = CentreTrip.fromJson(
    centreJson(id: 'FBD-084', name: 'BK Civil Hospital', nameHi: 'बी.के. सिविल अस्पताल', level: 'DH', roadKm: 14),
  );
  final nearby = [sdh, fru2, chandawali, fru1, bk]; // nearest first
  final centres = {'sdh': sdh, 'fru2': fru2, 'bk': bk};

  PlaceReply? cardFor(String question, {String reply = 'OK.'}) => placeReplyFor(
    ChatMessage(id: 'r', sender: 'vda', text: reply, textHi: '', timestamp: ''),
    ChatMessage(id: 'q', sender: 'user', text: question, textHi: '', timestamp: ''),
    nearby: nearby,
    village: ballabgarh,
  );

  test('a centre near the patient: near, where, which, its times, how far, the way, its number', () {
    for (final asked in [
      'hospitals near by home ?',
      'open and close time of my near by hospital',
      'nearest hospital',
      'where is the nearest hospital',
      'hospital near me',
      'nearby hospital',
      'which hospital is closest to me',
      'government hospital near my village',
      'any doctor near my home',
      'where can I see a doctor',
      'where should I go for treatment',
      'clinic near me',
      'nearest PHC',
      'health centre near me',
      'nearest govt hospital',
      'hospital timings',
      'what time does the hospital open',
      'when does the OPD open',
      'is the hospital open now',
      'is hospital open on sunday',
      'hospital closing time',
      'how far is the hospital',
      'how do I reach the hospital',
      'show me the way to hospital',
      'nearby hospital phone number',
      'i want to go to hospital',
      'which hospital should i go to',
      'near by hospitals list',
      'hospitals in my area',
      'sabse paas sarkari aspatal kaun sa hai',
      'paas mein hospital kahan hai',
      'nazdeek ka hospital',
      'najdik sarkari aspatal kaha hai',
      'nazdik hospital batao',
      'mere gaon ke paas hospital',
      'doctor kahan milega',
      'ilaaj ke liye kahan jaun',
      'hospital kab khulta hai',
      'OPD kitne baje khulti hai',
      'hospital kitne baje band hota hai',
      'aspatal kitni door hai',
      'hospital ka rasta batao',
      'hospital kaise jaun',
      'aaj hospital khula hai kya',
      'sunday ko hospital khula hai',
      'sarkari doctor kaha baithta hai',
      'hospital ka number do',
      'najdiki hospital',
      'नजदीकी अस्पताल कहाँ है',
      'मेरे पास कौन सा अस्पताल है',
      'सबसे नज़दीक सरकारी अस्पताल',
      'डॉक्टर कहाँ मिलेगा',
      'इलाज के लिए कहाँ जाऊँ',
      'अस्पताल कितने बजे खुलता है',
      'ओपीडी का समय क्या है',
      'रविवार को अस्पताल खुला है?',
      'अस्पताल कितनी दूर है',
      'अस्पताल का रास्ता बताओ',
      'पास का अस्पताल',
      'नज़दीकी स्वास्थ्य केंद्र',
      'अस्पताल का नंबर दो',
      'is there any hospital nearby',
      'closest govt hospital to my house',
      'where is sarkari hospital',
      'hospital kaha hai',
      'koi hospital hai paas me',
      'aspatal ka time batao',
      'hospital kitne baje tak khula rehta hai',
      'what are the OPD timings',
      'is the hospital closed on holidays',
      'how many km is the hospital',
      'route to hospital',
      'hospital jana hai kaise jaye',
      'phone number of hospital',
      'sarkari hospital ka phone number',
      'सरकारी अस्पताल कहाँ है',
      'अस्पताल कब खुलता है',
      'अस्पताल जाना है रास्ता बताइए',
      'अस्पताल कितने किलोमीटर है',
      'nearest health center',
      'PHC kahan hai',
      'CHC ka time',
      'where do i go for checkup',
      'hospital',
      'health centre timing',
    ]) {
      expect(cardFor(asked), isNotNull, reason: asked);
    }
  });

  test("a service on Dr. Garima's list: the centres that have it", () {
    for (final (service, asked) in [
      ('tests', 'need to take a full blood test'),
      ('tests', 'where can i get a blood test'),
      ('bp_sugar', 'sugar test kahan hoga'),
      ('bp_sugar', 'BP check karwana hai'),
      ('xray', 'x-ray kahan hoga'),
      ('ultrasound', 'ultrasound karwana hai'),
      ('eye', 'eye checkup near me'),
      ('eye', 'aankh ka doctor kahan hai'),
      ('teeth', 'dentist kahan milega'),
      ('child', 'bacche ka doctor kahan hai'),
      ('delivery', 'delivery kahan karwaye'),
      ('pregnancy', 'pregnancy checkup kahan hoga'),
      ('tests', 'खून की जांच कहाँ होगी'),
      ('bp_sugar', 'शुगर की जांच कहाँ होगी'),
      ('bones', 'हड्डी का डॉक्टर कहाँ मिलेगा'),
      ('ecg', 'ECG karwana hai'),
      ('skin', 'skin doctor near me'),
      ('women', 'lady doctor kahan milegi'),
      ('tests', 'blood test timing'),
      ('xray', 'x ray ka time kya hai'),
      ('tests', 'TB ki jaanch kahan hogi'),
      ('eye', 'aankh dikhani hai kahan jaun'),
      ('ultrasound', 'sonography kahan hoti hai'),
      ('pregnancy', 'garbhvati mahila ki jaanch kahan hogi'),
      ('teeth', 'daant ka ilaaj kahan hoga'),
      ('delivery', 'delivery ke liye kaunsa hospital'),
    ]) {
      expect(cardFor(asked), isA<ServicePlace>().having((card) => card.serviceId, 'service', service), reason: asked);
    }
  });

  test('a centre the patient names, also as people say it ("FRU 2", "civil hospital")', () {
    for (final (centre, asked) in [
      ('bk', 'BK hospital kaise jaun'),
      ('sdh', 'SDH Ballabgarh ka number'),
      ('sdh', 'Ballabgarh hospital timing'),
      ('fru2', 'FRU 2 kahan hai'),
      ('bk', 'civil hospital phone number'),
      ('bk', 'BK civil hospital ka time'),
      ('sdh', 'SDH ballabgarh kitni door hai'),
    ]) {
      expect(cardFor(asked), isA<NamedPlace>().having((card) => card.centre, 'centre', centres[centre]), reason: asked);
    }
  });

  // The chat answers these from the ASHA guidelines: no card from the question alone.
  final forTheChat = [
    'where can I get vaccination for my child',
    'teeka kahan lagega',
    'CT scan kahan hoga',
    'dialysis kahan hota hai',
    'free medicine kahan milegi',
    'dawai kahan milegi',
    'is the doctor available today',
    'aaj doctor aaya hai kya',
    'is bed available in hospital',
    'how much does it cost at the hospital',
    'hospital ki fees kitni hai',
    'private hospital near me',
    'medical store near me',
    'chemist kahan hai',
    'how to book appointment',
    'appointment kaise milega',
    'which hospital takes ayushman card',
    'ayushman card wala hospital',
    'doctor sahab aaj aaye hain kya',
    'is doctor there today at PHC',
    'hospital me bed khali hai kya',
    'is treatment free in government hospital',
    'best private hospital in faridabad',
    'jan aushadhi kendra kahan hai',
    'BP ki dawai kahan milegi',
    'polio ki dawa kahan pilate hain',
    'bacche ko teeka kab aur kahan lagega',
    'doctor se milne ke liye token kaise milega',
    'x-ray ki fees kitni hai',
  ];

  test('what to answer or where to send the patient is the chat\'s: no card from the question', () {
    for (final asked in forTheChat) {
      expect(cardFor(asked), isNull, reason: asked);
    }
  });

  test('when the chat\'s reply sends the patient to the nearest doctor, the card follows the reply', () {
    for (final asked in forTheChat) {
      expect(
        cardFor(asked, reply: 'Please contact your nearest doctor or CHO.'),
        isA<NearestPlace>().having((card) => card.need, 'need', DirectionsNeed.doctor),
        reason: asked,
      );
    }
  });

  test('a question about health gets no card', () {
    for (final said in [
      'my BP is 150',
      'I have fever since 2 days',
      'what is diabetes',
      'how to take metformin',
      'sugar high hai kya khaun',
      'sir dard ho raha hai',
      'my blood test report shows high sugar',
      'what is my medicine schedule',
      'hello',
      'thank you',
      'मेरी दवाई कब लेनी है',
      'मुझे बुखार है',
      'can i eat rice',
      'explain my x-ray report',
      'doctor ne kya bola',
      'my doctor said take rest',
      'is metformin safe',
      'what does my prescription say',
      'my sugar is 250 what to do',
      'BP ki dawai kis time leni hai',
      'I feel dizzy',
      'pet me dard hai',
      'kya main chawal kha sakta hoon',
      'मुझे खांसी है',
      'how many tablets per day',
      'main kal hospital gaya tha doctor ne dawai badli',
      'hospital se discharge ho gaya ab kya karu',
      'my report is normal?',
      'what is HbA1c',
      'can I walk after food',
      'thanks doctor',
      'who are you',
      'mera naam kya hai',
      'I forgot my medicine',
      'चीनी कितनी खानी चाहिए',
      'sugar kam kaise kare',
      'should i stop my bp medicine',
      'when should i check my sugar',
      'is it normal to have headache after medicine',
      'ayushman card kaise banwaye',
      'my mother has fever what to do',
      'I am going to the hospital tomorrow for my check up, what should I take',
      'what time should I eat dinner',
      'बुखार में क्या खाएं',
      'can you set a reminder',
      'my eye is red',
      'अस्पताल का बिल कितना है',
    ]) {
      expect(cardFor(said), isNull, reason: said);
    }
  });
}
