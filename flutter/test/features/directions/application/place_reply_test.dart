import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/application/place_reply.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

import '../directions_samples.dart';

/// The hospital card under a chat reply: the same rule for the screen and the voice (21 Dec 2026).
void main() {
  const mohna = DirectionsVillage(code: '63582', name: 'Mohna', nameHi: 'मोहना', block: 'Ballabgarh');
  final phcMohna = CentreTrip.fromJson(
    centreJson(id: 'PHC-M', pmjayId: null, name: 'PHC Mohna', nameHi: 'मोहना प्राथमिक स्वास्थ्य केंद्र', level: 'PHC'),
  );
  final kurali = CentreTrip.fromJson(
    centreJson(
      id: 'CHC-K',
      pmjayId: null,
      name: 'CHC Kurali',
      nameHi: 'कुराली सामुदायिक स्वास्थ्य केंद्र',
      level: 'CHC',
    ),
  );
  final bk = CentreTrip.fromJson(
    centreJson(id: 'FBD-084', name: 'BK Civil Hospital', nameHi: 'बी.के. सिविल अस्पताल', level: 'DH'),
  );
  final fru = CentreTrip.fromJson(centreJson(id: 'FRU-2', pmjayId: null, name: 'FRU-2 Sector 3', level: 'CHC'));
  final nearby = [phcMohna, kurali, bk, fru]; // nearest first

  CentreTrip? named(String question) => centreNamedIn(question, nearby, village: mohna);

  group('a centre named in the question', () {
    test('by its own words, in English, Hinglish or Hindi, when the patient asks about it', () {
      expect(named('BK Civil kaise jaun?'), bk);
      expect(named('B.K. hospital ka number do'), bk);
      expect(named('b k civil hospital kitni door hai'), bk);
      expect(named('बी.के. सिविल अस्पताल कहाँ है?'), bk);
      expect(named('CHC Kurali ka phone number'), kurali);
      expect(named('कुराली वाला अस्पताल कितनी दूर है?'), kurali);
    });

    test('the patient\'s own village in the question does not pick its centre over the one asked about', () {
      expect(named('Mohna se BK Civil kaise jaun?'), bk);
      expect(named('Mohna se Kurali ka rasta'), kurali);
      // The village's centre itself, when the question says the kind of place.
      expect(named('PHC Mohna kahan hai?'), phcMohna);
      expect(named('मोहना का अस्पताल कहाँ है'), phcMohna);
    });

    test('not a question about a place, or no name we know: nothing', () {
      expect(named('BK Civil'), isNull); // no question
      expect(named('Mohna mein bukhar bahut hai, kahan jaun?'), isNull); // the village, no kind of place
      expect(named('nearest hospital kahan hai?'), isNull); // no name: the nearest card's job
      expect(named('sector 3 hospital kahan hai'), isNull); // "FRU-2 Sector 3" has no own words
      expect(centreNamedIn('BK Civil kaise jaun?', const []), isNull);
    });
  });

  group('the card under a reply', () {
    ChatMessage user(String text) => ChatMessage(id: 'q', sender: 'user', text: text, textHi: text, timestamp: '');
    ChatMessage reply(String text, {bool emergency = false}) =>
        ChatMessage(id: 'r', sender: 'vda', text: text, textHi: text, timestamp: '', isEscalationTrigger: emergency);
    PlaceReply? card(String question, String answer, {bool emergency = false}) => placeReplyFor(
      reply(answer, emergency: emergency),
      user(question),
      nearby: nearby,
      village: mohna,
    );

    test('a service first, then a named centre, then the kind of centre the reply sends the patient to', () {
      expect(card('CHC Kurali mein X-ray hota hai?', 'Yes.'), isA<ServicePlace>());
      expect((card('BK Civil kaise jaun?', 'Go to the nearest hospital.')! as NamedPlace).centre, bk);
      expect(
        (card('I have fever', 'Please go to the nearest hospital.')! as NearestPlace).need,
        DirectionsNeed.hospital,
      );
      expect(card('when do I take it', 'After food.'), isNull);
      // Asked in their own words for a government place nearby: the Hospitals tab's "Nearest to you" (a doctor).
      expect(
        (card('paas ka sarkari aspatal kahan hai', 'Near you:\n1. BK Civil')! as NearestPlace).need,
        DirectionsNeed.doctor,
      );
      expect((card('पास का सरकारी अस्पताल कहाँ है', 'नीचे देखें')! as NearestPlace).need, DirectionsNeed.doctor);
    });

    test('not under an emergency reply (the emergency card has its own), nor under the patient\'s message', () {
      expect(card('chest pain', 'Go to the nearest hospital now.', emergency: true), isNull);
      expect(placeReplyFor(user('nearest hospital'), null, nearby: nearby), isNull);
    });
  });

  test('the backend\'s own list of hospitals: two "Phone:" lines or more', () {
    ChatMessage reply(String text) => ChatMessage(id: 'r', sender: 'vda', text: text, textHi: text, timestamp: '');
    expect(isPlaceList(reply('Near you:\n1. BK Civil\nPhone: 0129 1\n2. CHC Kurali\nPhone: 0129 2')), isTrue);
    expect(isPlaceList(reply('Call the centre.\nPhone: 104')), isFalse);
    // Its "found none" too: under our card, which found the centre, it is never right (23 Dec test).
    expect(isPlaceList(reply('मुझे Faridabad के लिए कोई अस्पताल नहीं मिला। आप दूसरा ज़िला बता सकते हैं।')), isTrue);
    expect(isPlaceList(reply('I could not find a hospital for Faridabad. You can tell me another district.')), isTrue);
    expect(isPlaceList(reply('Take the tablet after food.')), isFalse);
    expect(placeListLine('hi'), 'आपके पास के सरकारी केंद्र नीचे दिए हैं।');
  });
}
