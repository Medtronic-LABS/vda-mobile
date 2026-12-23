import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

import '../directions_samples.dart';

void main() {
  test('a full answer: centre with its trip, steps, note, map points and nearby places', () {
    final answer = harphalaAnswer();
    expect(answer.status, DirectionsStatus.ok);
    expect(answer.emergency, isTrue);
    expect(answer.village, harphala);

    final centre = answer.centre!;
    expect(centre.id, 'FBD-083');
    expect(centre.pmjayId, 'HOSP6G02634');
    expect(centre.label(hi: true), 'बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल');
    expect(centre.distance(hi: true), '12 किमी');
    expect(centre.time(hi: true), 'ऑटो से 25 मिनट');
    expect(centre.time(hi: false), '25 min by auto');
    expect(centre.government, isTrue);
    expect(centre.pmjay, isTrue);
    expect(centre.phone, '8168109296');

    expect(answer.steps.map((step) => step.kind), ['start', 'via', 'road', 'rail', 'arrive']);
    expect(answer.steps.last.fromAddress, isTrue);
    expect(answer.steps.first.fromAddress, isFalse);
    expect(answer.note(hi: true), startsWith('गेट की सही जगह'));
    expect(answer.text(hi: true), startsWith('यह आपातकाल हो सकता है: अभी 108'));
    expect(answer.start!.lat, 28.27444);
    expect(answer.end!.lon, 77.329121);
    expect(answer.endApproximate, isTrue);
    expect(answer.routeLine, hasLength(4));
    expect(answer.alternatives.single.id, 'FBD-084');
  });

  test('an honest "we cannot answer", and the village question, read safely', () {
    final abstain = DirectionsAnswer.fromJson({'status': 'abstain', 'textHi': 'माफ़ कीजिए', 'textEn': 'Sorry'});
    expect(abstain.status, DirectionsStatus.abstain);
    expect(abstain.centre, isNull);
    expect(abstain.steps, isEmpty);
    expect(abstain.note(hi: true), isNull);

    final ask = DirectionsAnswer.fromJson({
      'status': 'ask',
      'choices': [harphala.toJson(), sikri.toJson()],
    });
    expect(ask.status, DirectionsStatus.ask);
    expect(ask.choices, [harphala, sikri]);
  });

  test('a private centre without a phone, and a centre in the patient village', () {
    final centre = CentreTrip.fromJson({
      ...centreJson(ownership: 'PRIVATE', phone: ''),
      'mode': 'in_village',
      'minutes': null,
    });
    expect(centre.government, isFalse);
    expect(centre.phone, isNull);
    expect(centre.minutes, isNull);
    expect(centre.mode, 'in_village');
  });

  test('villages: Hindi or English name; they compare by code', () {
    final village = DirectionsVillage.fromJson(harphala.toJson());
    expect(village.label(hi: true), 'हरफला');
    expect(village.label(hi: false), 'Harphala');
    expect(const DirectionsVillage(code: '63510', name: 'x', nameHi: 'y'), harphala);
    expect(harphala.hashCode, '63510'.hashCode);
  });

  test('map points come as {lat, lon} or [lat, lon]; anything else is no point', () {
    expect(GeoPoint.fromJson({'lat': 1, 'lon': 2})!.lon, 2.0);
    expect(GeoPoint.fromJson([3, 4])!.lat, 3.0);
    expect(GeoPoint.fromJson('nowhere'), isNull);
    expect(GeoPoint.fromJson([1]), isNull);
  });

  test('a directions answer reads its voice text, else its shown text', () {
    final spoken = DirectionsAnswer.fromJson({
      ...answerJson(emergency: false),
      'speakHi': 'हरफला से लगभग 12 किलोमीटर। फ़ोन 8 1 6 8 1, 0 9 2 9 6।',
      'speakEn': 'about 12.3 kilometres',
    });
    expect(spoken.speech(hi: true), endsWith('8 1 6 8 1, 0 9 2 9 6।'));
    expect(spoken.speech(hi: false), 'about 12.3 kilometres');
    final plain = DirectionsAnswer.fromJson(answerJson(emergency: false));
    expect(plain.speech(hi: true), plain.textHi);
  });

  test('not in the PWA: a card shows the distance, and the time only on foot', () {
    final byRoad = CentreTrip.fromJson(centreJson());
    expect(byRoad.summary(hi: true), '12 किमी');
    final walk = CentreTrip.fromJson({
      ...centreJson(),
      'mode': 'walk',
      'distanceHi': '800 मी',
      'distanceEn': '800 m',
      'timeHi': 'पैदल 10 मिनट',
      'timeEn': '10 min on foot',
    });
    expect(walk.summary(hi: true), '800 मी · पैदल 10 मिनट');
    expect(walk.summary(hi: false), '800 m · 10 min on foot');
  });
}
