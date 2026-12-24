import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

/// Government hospitals first, private last (PatientFacilitiesTab.tsx:24-29). Directory rows send GOVERNMENT or
/// PRIVATE in `ownership`; database rows send PUBLIC or PRIVATE in `facilityType`.
int ownershipRank(Facility facility) {
  final ownership = (facility.ownership ?? facility.facilityType)?.toUpperCase();
  if (ownership == 'GOVERNMENT' || ownership == 'PUBLIC') return 0;
  return ownership == 'PRIVATE' ? 2 : 1;
}

/// The grey tag on a hospital card (:31-36): सरकारी / निजी, or the raw facility type when ownership is unknown.
String? ownershipLabel(Facility facility, {required bool hi}) {
  final rank = ownershipRank(facility);
  if (rank == 0) return hi ? 'सरकारी' : 'Government';
  if (rank == 2) return hi ? 'निजी' : 'Private';
  return facility.facilityType;
}

/// The hospitals that match the search box, government first (:62-66). The search looks at the name, facility
/// type, district and city, not the address. Hospitals of the same rank keep the server's order (A to Z), because
/// the PWA's sort keeps equal items in place.
List<Facility> searchFacilities(List<Facility> facilities, String query) {
  final normalized = query.trim().toLowerCase();
  final matches = [
    for (final (index, facility) in facilities.indexed)
      if (normalized.isEmpty ||
          [
            facility.name,
            facility.facilityType,
            facility.district,
            facility.city,
          ].any((value) => value != null && value.toLowerCase().contains(normalized)))
        (index, facility),
  ];
  matches.sort((left, right) {
    final byRank = ownershipRank(left.$2) - ownershipRank(right.$2);
    return byRank != 0 ? byRank : left.$1 - right.$1;
  });
  return [for (final (_, facility) in matches) facility];
}

/// The schemes whose name matches the search box (:67-68). Only the name is searched.
List<HealthScheme> searchSchemes(List<HealthScheme> schemes, String query) {
  final normalized = query.trim().toLowerCase();
  return [
    for (final scheme in schemes)
      if (normalized.isEmpty || scheme.name.toLowerCase().contains(normalized)) scheme,
  ];
}
