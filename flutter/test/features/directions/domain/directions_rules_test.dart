import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_rules.dart';

import '../directions_samples.dart';

void main() {
  group('needForReply', () {
    test('a reply that sends the patient to the nearest hospital gets the way to a hospital', () {
      expect(needForReply('Please go to the nearest hospital today.'), DirectionsNeed.hospital);
      expect(needForReply('Nearby ABDM hospital'), DirectionsNeed.hospital); // the chat's English chip
      expect(needForReply('तुरंत नजदीकी बड़े अस्पताल जाएं।'), DirectionsNeed.hospital);
      expect(needForReply('पास के सरकारी अस्पताल में दिखाएँ'), DirectionsNeed.hospital);
      // The chat button's words typed in English letters.
      expect(needForReply('najdiki sarkari aspatal'), DirectionsNeed.hospital);
      expect(needForReply('nazdeek hospital kaha hai'), DirectionsNeed.hospital);
    });

    test('a reply that sends the patient to the nearest health centre gets the way to a centre', () {
      expect(needForReply('Visit your nearest health centre for a BP check.'), DirectionsNeed.routine);
      expect(needForReply('नज़दीकी स्वास्थ्य केंद्र पर जाँच कराएँ।'), DirectionsNeed.routine);
      expect(needForReply('Please visit the nearest centre to get your BP checked.'), DirectionsNeed.routine);
      expect(needForReply('कृपया नज़दीकी केंद्र पर जाएँ।'), DirectionsNeed.routine);
    });

    test('a reply that sends the patient to the nearest doctor gets the way to a centre with a doctor', () {
      expect(
        needForReply(
          'Sorry, I cannot advise on diagnosing or treating an illness. Please contact your nearest doctor.',
        ),
        DirectionsNeed.doctor,
      );
      expect(needForReply('कृपया अपने नज़दीकी डॉक्टर से संपर्क करें।'), DirectionsNeed.doctor);
    });

    test('other replies get no directions', () {
      expect(needForReply('Take your medicine after food.'), isNull);
      expect(needForReply('This hospital list is from the government.'), isNull);
      expect(needForReply(''), isNull);
    });
  });

  group('asksForNearbyCentre', () {
    test('a patient asking for a government place near them, as people type it', () {
      for (final asked in [
        'paas ka sarkari aspatal kahan hai',
        'Paas ke hospital ka rasta',
        'mere paas koi hospital hai kya',
        'sarkari aspatal kahan hai',
        'government hospital kidhar hai',
        'पास का सरकारी अस्पताल कहाँ है',
        'आस पास कोई अस्पताल है?',
        'सरकारी अस्पताल कहाँ है',
      ]) {
        expect(asksForNearbyCentre(asked), isTrue, reason: asked);
      }
    });

    test('a hospital named in passing is not a question for a centre nearby', () {
      for (final said in [
        'main kal hospital gaya tha',
        'sarkari aspatal mein dawai mili thi',
        'Please pass the report to your doctor.',
        'सरकारी अस्पताल से दवा मिली',
        'Take your medicine after food.',
      ]) {
        expect(asksForNearbyCentre(said), isFalse, reason: said);
      }
    });
  });

  group('TripIndex', () {
    final trips = TripIndex(harphalaNearby.centres);

    test('finds a hospital card by its PM-JAY id, our id, or its name', () {
      expect(trips.find(id: 'HOSP6G02634', name: 'anything')?.id, 'FBD-083');
      expect(trips.find(id: 'FBD-072', name: '')?.id, 'FBD-072');
      expect(trips.find(id: 'db-row-1', name: 'B.K. Civil Hospital')?.id, 'FBD-084'); // dots and case ignored
      expect(trips.find(id: 'db-row-1', name: 'bk civil hospital')?.id, 'FBD-084');
      expect(trips.find(id: 'unknown', name: 'Apollo'), isNull);
    });

    test('is empty without trips', () {
      expect(TripIndex(const []).isEmpty, isTrue);
      expect(trips.isEmpty, isFalse);
    });
  });

  group('nearestFirst', () {
    CentreTrip trip(int minutes, double km) => CentreTrip.fromJson(centreJson(minutes: minutes, roadKm: km));

    test('orders by road distance (what the card shows), then travel time; no trip keeps its order at the end', () {
      final trips = {'far': trip(30, 17.5), 'near': trip(10, 2.7), 'nearer': trip(10, 2.2), 'highway': trip(15, 9)};
      final sorted = nearestFirst(['none-1', 'far', 'highway', 'near', 'none-2', 'nearer'], (name) => trips[name]);
      expect(sorted, ['nearer', 'near', 'highway', 'far', 'none-1', 'none-2']);
      final sameKm = {'slow': trip(20, 5), 'quick': trip(10, 5)};
      expect(nearestFirst(['slow', 'quick'], (name) => sameKm[name]), ['quick', 'slow']);
    });

    test('equal trips keep their order', () {
      final same = trip(10, 2);
      expect(nearestFirst(['b', 'a'], (_) => same), ['b', 'a']);
    });
  });
}
