import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_rules.dart';

void main() {
  // In the server's order (A to Z), as the backend sends them.
  const facilities = [
    Facility(id: 'a', name: 'Apollo Clinic', facilityType: 'PRIVATE', city: 'Faridabad'),
    Facility(id: 'b', name: 'BK Civil Hospital', facilityType: 'Hospital', ownership: 'GOVERNMENT'),
    Facility(id: 'c', name: 'CHC Ballabgarh', facilityType: 'public', district: 'Faridabad'),
    Facility(id: 'd', name: 'Dispensary 7', facilityType: 'Clinic'),
    Facility(id: 'e', name: 'ESIC Hospital', ownership: 'Government', address: 'NH-3, Faridabad'),
    Facility(id: 'f', name: 'Fortis', ownership: 'PRIVATE', facilityType: 'PUBLIC'),
  ];

  List<String> ids(List<Facility> list) => [for (final facility in list) facility.id];

  group('ownership (PatientFacilitiesTab.tsx:24-36)', () {
    test('ownership wins over the facility type; case does not matter', () {
      expect([for (final facility in facilities) ownershipRank(facility)], [2, 0, 0, 1, 0, 2]);
    });

    test('the tag says सरकारी / निजी, or the raw type when ownership is unknown', () {
      expect(
        [for (final facility in facilities) ownershipLabel(facility, hi: true)],
        ['निजी', 'सरकारी', 'सरकारी', 'Clinic', 'सरकारी', 'निजी'],
      );
      expect(ownershipLabel(facilities[1], hi: false), 'Government');
      expect(ownershipLabel(facilities[0], hi: false), 'Private');
      expect(ownershipLabel(const Facility(id: 'x', name: 'X'), hi: true), isNull);
    });
  });

  group('search and order (:62-68)', () {
    test('government first, then unknown, then private; equal ones keep the server order', () {
      expect(ids(searchFacilities(facilities, '')), ['b', 'c', 'e', 'd', 'a', 'f']);
    });

    test('hospitals match the name, type, district or city, not the address; spaces and case are ignored', () {
      expect(ids(searchFacilities(facilities, '  HOSPITAL ')), ['b', 'e']); // the name or the type
      expect(ids(searchFacilities(facilities, 'faridabad')), ['c', 'a']); // district, city; not e's address
      expect(ids(searchFacilities(facilities, 'clinic')), ['d', 'a']);
      expect(ids(searchFacilities(facilities, 'NH-3')), isEmpty);
    });

    test('schemes match the name only', () {
      const schemes = [
        HealthScheme(id: '1', name: 'Ayushman Bharat PM-JAY', description: 'Cashless hospital care'),
        HealthScheme(id: '2', name: 'Chirayu Haryana'),
      ];
      expect([for (final scheme in searchSchemes(schemes, 'haryana')) scheme.id], ['2']);
      expect(searchSchemes(schemes, 'cashless'), isEmpty);
      expect(searchSchemes(schemes, ' '), hasLength(2));
    });
  });
}
