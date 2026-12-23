import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/service_hours.dart';

// "Open now" and "Opens Tuesday 2 PM", from the days and times of Dr. Garima's list (23 Dec 2026), on the phone's clock.

/// 23 Dec 2026 is a Wednesday.
DateTime _wed(int hour, [int minute = 0]) => DateTime(2026, 12, 23, hour, minute);

const _phcOpd = [
  ServiceSlot(days: [1, 2, 3, 4, 5, 6, 7], from: 540, to: 720),
]; // daily 9-12
const _eyeTuesday = [
  ServiceSlot(days: [2], from: 840, to: 900),
]; // Tue 2-3 PM
const _ultrasound = [
  ServiceSlot(days: [1, 2, 3, 4, 5], from: 540, to: 1020),
  ServiceSlot(days: [6], from: 540, to: 780),
]; // Mon-Fri 9-5, Sat 9-1
const _labour = [
  ServiceSlot(days: [1, 2, 3, 4, 5, 6, 7], from: 0, to: 1440, allDay: true),
];

void main() {
  group('openStatus', () {
    test('open now, until it closes', () {
      final status = openStatus(_phcOpd, _wed(10, 30));
      expect(status.kind, OpenKind.openNow);
      expect(status.minute, 720);
      expect(status.open, isTrue);
    });

    test('opens later today, tomorrow, or on its day', () {
      expect(openStatus(_phcOpd, _wed(7)).kind, OpenKind.laterToday);
      final tomorrow = openStatus(_phcOpd, _wed(12)); // closed at 12 sharp
      expect(tomorrow.kind, OpenKind.tomorrow);
      expect(tomorrow.minute, 540);
      final tuesday = openStatus(_eyeTuesday, _wed(10));
      expect(tuesday.kind, OpenKind.later);
      expect(tuesday.day, 2);
      expect(tuesday.minute, 840);
      expect(tuesday.today, isFalse);
    });

    test('a week ahead when today\'s time has passed and no other day has it', () {
      final tuesdayEvening = DateTime(2026, 12, 22, 18); // Tuesday 6 PM
      final next = openStatus(_eyeTuesday, tuesdayEvening);
      expect(next.kind, OpenKind.later);
      expect(next.day, 2);
    });

    test('two times on different days: Saturday\'s own hours', () {
      final saturday = DateTime(2026, 12, 26, 14); // Saturday 2 PM: closed at 1
      final next = openStatus(_ultrasound, saturday);
      expect(next.kind, OpenKind.later); // Sunday none, Monday 9 AM is two days ahead
      expect(next.day, 1);
      expect(next.minute, 540);
      expect(openStatus(_ultrasound, DateTime(2026, 12, 26, 12)).kind, OpenKind.openNow);
    });

    test('day and night, every day', () {
      expect(openStatus(_labour, _wed(3)).kind, OpenKind.allDay);
      expect(openStatus(_labour, _wed(3)).open, isTrue);
    });

    test('no time on her list, or hours without days: not known, so nothing is said', () {
      expect(openStatus(const [], _wed(10)).kind, OpenKind.unknown);
      expect(openStatus(const [ServiceSlot(days: null, from: 540, to: 1020)], _wed(10)).kind, OpenKind.unknown);
    });
  });

  group('HoursTexts', () {
    const en = HoursTexts(hi: false);
    const hi = HoursTexts(hi: true);

    test('times of day', () {
      expect(en.clock(540), '9 AM');
      expect(en.clock(510), '8:30 AM');
      expect(en.clock(720), '12 PM');
      expect(en.clock(1020), '5 PM');
      expect(hi.clock(540), 'सुबह 9 बजे');
      expect(hi.clock(840), 'दोपहर 2 बजे');
      expect(hi.clock(1020), 'शाम 5 बजे');
      expect(hi.clock(1200), 'रात 8 बजे');
    });

    test('the status in a few words, in both languages', () {
      expect(en.status(openStatus(_phcOpd, _wed(10))), 'Open now · till 12 PM');
      expect(hi.status(openStatus(_phcOpd, _wed(10))), 'अभी खुला है · दोपहर 12 बजे तक');
      expect(en.status(openStatus(_phcOpd, _wed(7))), 'Opens today 9 AM');
      expect(hi.status(openStatus(_phcOpd, _wed(7))), 'आज सुबह 9 बजे खुलेगा');
      expect(en.status(openStatus(_phcOpd, _wed(13))), 'Opens tomorrow 9 AM');
      expect(hi.status(openStatus(_phcOpd, _wed(13))), 'कल सुबह 9 बजे खुलेगा');
      expect(en.status(openStatus(_eyeTuesday, _wed(10))), 'Opens Tuesday 2 PM');
      expect(hi.status(openStatus(_eyeTuesday, _wed(10))), 'मंगलवार दोपहर 2 बजे खुलेगा');
      expect(en.status(openStatus(_labour, _wed(10))), 'Open 24 hours');
      expect(hi.status(openStatus(_labour, _wed(10))), '24 घंटे खुला');
      expect(en.status(OpenStatus.unknown), isNull);
    });
  });

  test('a centre from the server: her services, times, tests, villages and its PHC', () {
    final centre = CentreTrip.fromJson({
      'id': 'FBD-004',
      'name': 'Sub-centre Atali',
      'nameHi': 'अटाली उप स्वास्थ्य केंद्र',
      'level': 'SHC',
      'ownership': 'PUBLIC',
      'services': ['pregnancy', 'tests'],
      'aliases': ['Sub-centre Atali old'],
      'offers': [
        {
          'service': 'pregnancy',
          'en': 'ANC and extended health clinic',
          'hi': 'गर्भावस्था जाँच (ANC) और स्वास्थ्य क्लिनिक',
          'times': [
            {
              'days': [6],
              'from': '10:00',
              'to': '12:00',
            },
          ],
          'whenEn': 'Saturday 10 AM–12 PM',
          'whenHi': 'शनिवार, सुबह 10 से दोपहर 12 बजे',
        },
        {'service': 'tests', 'en': 'Tests at the sub-centre', 'hi': 'उप-केंद्र पर जाँच', 'times': <Object>[]},
      ],
      'tests': [
        {'en': 'Blood sugar', 'hi': 'ब्लड शुगर'},
      ],
      'facts': <Object>[],
      'villagesServed': [
        {'en': 'Atali', 'hi': 'अटाली'},
      ],
      'under': 'FBD-063',
    });
    expect(centre.listed, isTrue);
    expect(centre.mainOffer!.service, 'pregnancy');
    expect(centre.offerFor('pregnancy')!.times.single.from, 600);
    expect(centre.offerFor('pregnancy')!.when(hi: true), 'शनिवार, सुबह 10 से दोपहर 12 बजे');
    expect(centre.offerFor('tests')!.when(hi: false), '');
    expect(centre.offerFor('doctor'), isNull);
    expect(centre.tests.single.text(hi: true), 'ब्लड शुगर');
    expect(centre.villagesServed.single.en, 'Atali');
    expect(centre.under, 'FBD-063');
    expect(centre.aliases, ['Sub-centre Atali old']);

    final unlisted = CentreTrip.fromJson({'id': 'FBD-091', 'name': 'CHC Kurali', 'services': <Object>[]});
    expect(unlisted.listed, isFalse);
    expect(unlisted.mainOffer, isNull);
  });

  test('a centre in the patient\'s own village says "Nearby", never "0.0 km"', () {
    final inVillage = CentreTrip.fromJson({
      'id': 'FBD-004',
      'name': 'Sub-centre Atali',
      'mode': 'in_village',
      'roadKm': 0.0,
      'distanceHi': 'पास में',
      'distanceEn': '0.0 km',
      'timeHi': 'गाँव में ही',
      'timeEn': 'in your village',
    });
    expect(inVillage.distance(hi: false), 'Nearby · in your village');
    expect(inVillage.distance(hi: true), 'पास में · आपके गाँव में');
    expect(inVillage.summary(hi: false), 'Nearby · in your village');
    final steps = CentreTrip.fromJson({'id': 'X', 'name': 'X', 'mode': 'walk', 'roadKm': 0.2, 'distanceEn': '0.2 km'});
    expect(steps.distance(hi: false), 'Nearby');
  });
}
