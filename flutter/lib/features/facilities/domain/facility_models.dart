/// One hospital or clinic from `GET /patient/facilities` (PWA `Facility`, types/index.ts:175-193).
/// Only the fields the Hospitals list shows or sorts by are kept; the PWA ignores the others too.
class Facility {
  const Facility({
    required this.id,
    required this.name,
    this.facilityType,
    this.ownership,
    this.address,
    this.city,
    this.district,
    this.state,
    this.contactNumber,
    this.pmjayListed = false,
  });

  factory Facility.fromJson(Map<String, dynamic> json) => Facility(
    id: '${json['id']}',
    name: json['name']?.toString() ?? '',
    facilityType: json['facilityType']?.toString(),
    ownership: json['ownership']?.toString(),
    address: json['address']?.toString(),
    city: json['city']?.toString(),
    district: json['district']?.toString(),
    state: json['state']?.toString(),
    contactNumber: json['contactNumber']?.toString(),
    pmjayListed: json['pmjayListed'] == true,
  );

  final String id;
  final String name;

  /// Database rows send PUBLIC or PRIVATE here; directory rows send a kind of facility.
  final String? facilityType;

  /// Directory rows send GOVERNMENT or PRIVATE here; database rows send null.
  final String? ownership;
  final String? address;
  final String? city;
  final String? district;
  final String? state;
  final String? contactNumber;
  final bool pmjayListed;
}

/// One government scheme from `GET /patient/schemes` (PWA `HealthScheme`, types/index.ts:195-210).
/// `coverageInformation` and the other fields the PWA never shows are not kept.
class HealthScheme {
  const HealthScheme({
    required this.id,
    required this.name,
    this.description,
    this.eligibilityCriteria,
    this.benefitsDescription,
    this.requiredDocuments = const [],
    this.applicationProcess,
    this.officialUrl,
    this.helpline,
  });

  factory HealthScheme.fromJson(Map<String, dynamic> json) => HealthScheme(
    id: '${json['id']}',
    name: json['name']?.toString() ?? '',
    description: json['description']?.toString(),
    eligibilityCriteria: json['eligibilityCriteria']?.toString(),
    benefitsDescription: json['benefitsDescription']?.toString(),
    requiredDocuments: [for (final document in json['requiredDocuments'] as List? ?? const []) document.toString()],
    applicationProcess: json['applicationProcess']?.toString(),
    officialUrl: json['officialUrl']?.toString(),
    helpline: json['helpline']?.toString(),
  );

  final String id;
  final String name;
  final String? description;
  final String? eligibilityCriteria;
  final String? benefitsDescription;
  final List<String> requiredDocuments;
  final String? applicationProcess;
  final String? officialUrl;
  final String? helpline;
}

/// The area the server matched: the patient's registered state and district. Shown under the tab title.
class DirectoryScope {
  const DirectoryScope({required this.state, required this.district});

  final String state;
  final String district;

  @override
  bool operator ==(Object other) => other is DirectoryScope && other.state == state && other.district == district;

  @override
  int get hashCode => Object.hash(state, district);
}

/// The reply of `GET /patient/facilities`. Its `notice` is not shown in the PWA, so it is not kept.
class FacilityDirectory {
  const FacilityDirectory({this.scope, this.facilities = const []});

  factory FacilityDirectory.fromJson(Map<String, dynamic> json) {
    final scope = json['scope'];
    return FacilityDirectory(
      scope: scope is Map
          ? DirectoryScope(state: scope['state']?.toString() ?? '', district: scope['district']?.toString() ?? '')
          : null,
      facilities: [
        for (final facility in json['facilities'] as List) Facility.fromJson(facility as Map<String, dynamic>),
      ],
    );
  }

  final DirectoryScope? scope;
  final List<Facility> facilities;
}

/// The reply of `GET /patient/schemes`. Only the list is used, as in the PWA.
class SchemeDirectory {
  const SchemeDirectory({this.schemes = const []});

  factory SchemeDirectory.fromJson(Map<String, dynamic> json) => SchemeDirectory(
    schemes: [for (final scheme in json['schemes'] as List) HealthScheme.fromJson(scheme as Map<String, dynamic>)],
  );

  final List<HealthScheme> schemes;
}
