// Directions data shapes: the replies of the directions calls (facility-geocoding/vda_directions/api.py).
// Not in the PWA: this feature is new.

/// What the patient needs; the server picks the lowest level of care that gives it.
enum DirectionsNeed {
  /// A check-up, BP or sugar: the nearest government health centre.
  routine,

  /// A doctor: the nearest centre with a doctor (PHC or above).
  doctor,

  /// A hospital (CHC or above).
  hospital,

  /// An emergency: the answer always starts with "call 108".
  emergency,
}

/// A village the patient can choose.
class DirectionsVillage {
  const DirectionsVillage({required this.code, required this.name, required this.nameHi, this.block = ''});

  factory DirectionsVillage.fromJson(Map<String, dynamic> json) => DirectionsVillage(
    code: '${json['code']}',
    name: json['name']?.toString() ?? '',
    nameHi: json['nameHi']?.toString() ?? json['name']?.toString() ?? '',
    block: json['block']?.toString() ?? '',
  );

  final String code;
  final String name;
  final String nameHi;
  final String block;

  String label({required bool hi}) => hi ? nameHi : name;

  Map<String, dynamic> toJson() => {'code': code, 'name': name, 'nameHi': nameHi, 'block': block};

  @override
  bool operator ==(Object other) => other is DirectionsVillage && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

/// A centre and the trip to it from the patient's village.
class CentreTrip {
  const CentreTrip({
    required this.id,
    required this.name,
    required this.nameHi,
    required this.distanceHi,
    required this.distanceEn,
    required this.timeHi,
    required this.timeEn,
    this.pmjayId,
    this.level = '',
    this.kindHi = '',
    this.government = true,
    this.pmjay = false,
    this.phone,
    this.roadKm = 0,
    this.minutes,
    this.mode = 'auto',
    this.hasLine = true,
    this.point,
    this.pointApproximate = true,
    this.services = const [],
    this.offerings = const [],
    this.tests = const [],
    this.facts = const [],
    this.villagesServed = const [],
    this.under,
    this.aliases = const [],
  });

  factory CentreTrip.fromJson(Map<String, dynamic> json) => CentreTrip(
    id: '${json['id']}',
    pmjayId: json['pmjayId']?.toString(),
    name: json['name']?.toString() ?? '',
    nameHi: json['nameHi']?.toString() ?? json['name']?.toString() ?? '',
    level: json['level']?.toString() ?? '',
    kindHi: json['kindHi']?.toString() ?? '',
    government: json['ownership'] != 'PRIVATE',
    pmjay: json['pmjay'] == true,
    phone: (json['phone']?.toString() ?? '').isEmpty ? null : json['phone'].toString(),
    roadKm: (json['roadKm'] as num?)?.toDouble() ?? 0,
    minutes: (json['minutes'] as num?)?.toInt(),
    mode: json['mode']?.toString() ?? 'auto',
    distanceHi: json['distanceHi']?.toString() ?? '',
    distanceEn: json['distanceEn']?.toString() ?? '',
    timeHi: json['timeHi']?.toString() ?? '',
    timeEn: json['timeEn']?.toString() ?? '',
    hasLine: json['hasLine'] != false,
    point: GeoPoint.fromJson(json['point']),
    pointApproximate: json['point'] is Map ? (json['point'] as Map)['approximate'] != false : true,
    services: [for (final id in json['services'] as List? ?? const []) '$id'],
    offerings: [
      for (final offer in json['offers'] as List? ?? const [])
        if (offer is Map) ServiceOffer.fromJson(offer),
    ],
    tests: [for (final test in json['tests'] as List? ?? const []) BiText.fromJson(test)],
    facts: [for (final fact in json['facts'] as List? ?? const []) BiText.fromJson(fact)],
    villagesServed: [for (final village in json['villagesServed'] as List? ?? const []) BiText.fromJson(village)],
    under: (json['under']?.toString() ?? '').isEmpty ? null : json['under'].toString(),
    aliases: [for (final alias in json['aliases'] as List? ?? const []) '$alias'],
  );

  /// Our facility id (FBD-083). [pmjayId] is the backend directory's id for the same place (HOSP6G...).
  final String id;
  final String? pmjayId;
  final String name;
  final String nameHi;

  /// SC, PHC, CHC, SDH or DH.
  final String level;

  /// The kind of place in Hindi, for example "प्राथमिक स्वास्थ्य केंद्र".
  final String kindHi;
  final bool government;
  final bool pmjay;
  final String? phone;
  final double roadKm;

  /// Minutes on the way; null when the centre is in the patient's own village.
  final int? minutes;

  /// auto, walk or in_village.
  final String mode;

  /// We have the road route to it (line on the map and the steps). A server that does not say counts as yes.
  final bool hasLine;

  /// The way there can be shown properly: a road route, or the centre is in the patient's own village.
  bool get routed => hasLine || mode == 'in_village';

  /// The centre's own point, for the map and "open in Google Maps". Null when we have no location for it.
  final GeoPoint? point;

  /// [point] is an estimate (the village or a 2019 government point), not the building itself.
  final bool pointApproximate;

  /// The services it offers ([CareService.id]), from Dr. Garima's list for the pilot area (23 Dec 2026). Empty for a
  /// centre she does not list: the app does not guess.
  final List<String> services;

  bool offers(String serviceId) => services.contains(serviceId);

  /// Each service with its name at this centre and its days and times, as on her list.
  final List<ServiceOffer> offerings;

  /// The tests done here ("Malaria", "मलेरिया").
  final List<BiText> tests;

  /// Other things her list says ("Ambulance: 1").
  final List<BiText> facts;

  /// For a sub-centre: the villages it serves.
  final List<BiText> villagesServed;

  /// For a sub-centre: the id of the PHC it comes under.
  final String? under;

  /// Other spellings of the name (the census one, "Sub-centre Naryala"), for finding it by name.
  final List<String> aliases;

  /// On Dr. Garima's list: its services come with days and times.
  bool get listed => offerings.isNotEmpty;

  /// The service at this centre, with its times; null when it does not offer it.
  ServiceOffer? offerFor(String serviceId) => offerings.where((offer) => offer.service == serviceId).firstOrNull;

  /// What the centre is mostly visited for: its doctor, else its pregnancy clinic, else its first service with times.
  ServiceOffer? get mainOffer =>
      offerFor('doctor') ??
      offerFor('pregnancy') ??
      offerings.where((offer) => offer.times.isNotEmpty).firstOrNull ??
      offerings.firstOrNull;
  final String distanceHi;
  final String distanceEn;
  final String timeHi;
  final String timeEn;

  String label({required bool hi}) => hi ? nameHi : name;

  /// How far: "6.3 km"; "Nearby · in your village" for a centre in the patient's own village, and "Nearby" for one a
  /// few steps away, never "0.0 km" (23 Dec 2026, Harish).
  String distance({required bool hi}) {
    if (mode == 'in_village') return hi ? 'पास में · आपके गाँव में' : 'Nearby · in your village';
    if (mode == 'walk' && roadKm < 0.3) return hi ? 'पास में' : 'Nearby';
    return hi ? distanceHi : distanceEn;
  }

  String time({required bool hi}) => hi ? timeHi : timeEn;

  /// What a card shows: the distance, and the time only on foot or in the village ("पैदल 10 मिनट"). The time by
  /// vehicle is an estimate for a shared auto or tempo, so it is shown only in the directions themselves.
  String summary({required bool hi}) =>
      mode == 'auto' || mode == 'in_village' ? distance(hi: hi) : '${distance(hi: hi)} · ${time(hi: hi)}';
}

/// Every centre near the patient's village, nearest first.
class NearbyCentres {
  const NearbyCentres({
    this.centres = const [],
    this.catalogue = ServiceCatalogue.empty,
    this.villagePoint,
    this.homeCentres = const [],
  });

  factory NearbyCentres.fromJson(Map<String, dynamic> json) => NearbyCentres(
    centres: [
      for (final centre in json['facilities'] as List? ?? const []) CentreTrip.fromJson(centre as Map<String, dynamic>),
    ],
    catalogue: ServiceCatalogue.fromJson(json),
    villagePoint: GeoPoint.fromJson(json['villagePoint']),
    homeCentres: [for (final id in json['homeCentres'] as List? ?? const []) '$id'],
  );

  final List<CentreTrip> centres;

  /// The services the patient can search for ("एक्स-रे", "आँख के डॉक्टर"), from the server. Not in the PWA.
  final ServiceCatalogue catalogue;

  /// The village's own point: where the map starts.
  final GeoPoint? villagePoint;

  /// The village's own sub-centre and its PHC ([CentreTrip.id]s), when Dr. Garima's list names the village.
  final List<String> homeCentres;
}

/// A text in both languages: a test ("Malaria", "मलेरिया"), a fact, a village.
class BiText {
  const BiText({required this.en, required this.hi});

  factory BiText.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    final en = map['en']?.toString() ?? '';
    return BiText(en: en, hi: map['hi']?.toString() ?? en);
  }

  final String en;
  final String hi;

  String text({required bool hi}) => hi ? this.hi : en;
}

/// One time a service runs: the days (1 = Monday ... 7 = Sunday; null when the list gives none) and the hours, in
/// minutes after midnight. [allDay]: day and night, every day (the SDH's labour room).
class ServiceSlot {
  const ServiceSlot({required this.days, required this.from, required this.to, this.allDay = false});

  factory ServiceSlot.fromJson(Map<dynamic, dynamic> json) => ServiceSlot(
    days: json['days'] is List ? [for (final day in json['days'] as List) (day as num).toInt()] : null,
    from: _minutes(json['from']),
    to: _minutes(json['to']),
    allDay: json['allDay'] == true,
  );

  final List<int>? days;
  final int from;
  final int to;
  final bool allDay;

  static int _minutes(Object? clock) {
    final parts = '${clock ?? ''}'.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }
}

/// A service at one centre, as Dr. Garima's list gives it: its name there ("Eye specialist (speciality OPD)"), when
/// it runs, and the same as words from the server ("Tuesday 2–3 PM", "मंगलवार, दोपहर 2 से 3 बजे"; empty when her
/// list gives no time).
class ServiceOffer {
  const ServiceOffer({
    required this.service,
    required this.en,
    required this.hi,
    this.times = const [],
    this.whenEn = '',
    this.whenHi = '',
  });

  factory ServiceOffer.fromJson(Map<dynamic, dynamic> json) => ServiceOffer(
    service: '${json['service'] ?? ''}',
    en: '${json['en'] ?? ''}',
    hi: '${json['hi'] ?? json['en'] ?? ''}',
    times: [
      for (final slot in json['times'] as List? ?? const [])
        if (slot is Map) ServiceSlot.fromJson(slot),
    ],
    whenEn: '${json['whenEn'] ?? ''}',
    whenHi: '${json['whenHi'] ?? ''}',
  );

  /// Its [CareService.id].
  final String service;
  final String en;
  final String hi;
  final List<ServiceSlot> times;
  final String whenEn;
  final String whenHi;

  String label({required bool hi}) => hi ? this.hi : en;

  /// Its days and times as words; empty when not known.
  String when({required bool hi}) => hi ? whenHi : whenEn;
}

/// One service a patient can look for (17 Dec meeting: "I need an X-ray: where do I go?").
class CareService {
  const CareService({required this.id, required this.hi, required this.en, this.top = false});

  final String id;
  final String hi;
  final String en;

  /// One of the first tiles; the others are under "More".
  final bool top;

  String label({required bool hi}) => hi ? this.hi : en;
}

/// The services, and the line said under them (the times are the usual week, not a promise: "call before you go").
class ServiceCatalogue {
  const ServiceCatalogue({this.services = const [], this.noteHi = '', this.noteEn = ''});

  factory ServiceCatalogue.fromJson(Map<String, dynamic> json) {
    final note = json['serviceNote'] is Map ? json['serviceNote'] as Map : const {};
    return ServiceCatalogue(
      services: [
        for (final item in json['services'] as List? ?? const [])
          if (item is Map && '${item['id'] ?? ''}'.isNotEmpty)
            CareService(
              id: '${item['id']}',
              hi: '${item['hi'] ?? item['en'] ?? ''}',
              en: '${item['en'] ?? ''}',
              top: item['top'] == true,
            ),
      ],
      noteHi: note['hi']?.toString() ?? '',
      noteEn: note['en']?.toString() ?? '',
    );
  }

  static const empty = ServiceCatalogue();

  final List<CareService> services;
  final String noteHi;
  final String noteEn;

  bool get isEmpty => services.isEmpty;
  String note({required bool hi}) => hi ? noteHi : noteEn;
  CareService? byId(String? id) => services.where((service) => service.id == id).firstOrNull;
}

/// One numbered step. [kind] picks the icon: start, via, road, rail, canal, walk or arrive.
class DirectionsStep {
  const DirectionsStep({required this.kind, required this.hi, required this.en, this.fromAddress = false});

  factory DirectionsStep.fromJson(Map<String, dynamic> json) => DirectionsStep(
    kind: json['kind']?.toString() ?? '',
    hi: json['hi']?.toString() ?? '',
    en: json['en']?.toString() ?? '',
    fromAddress: json['source'] == 'address',
  );

  final String kind;
  final String hi;
  final String en;

  /// The landmark comes from the official address, not from someone who went there.
  final bool fromAddress;

  String text({required bool hi}) => hi ? this.hi : en;
}

/// A point on the map.
class GeoPoint {
  const GeoPoint(this.lat, this.lon);

  static GeoPoint? fromJson(Object? json) {
    if (json is Map && json['lat'] is num && json['lon'] is num) {
      return GeoPoint((json['lat'] as num).toDouble(), (json['lon'] as num).toDouble());
    }
    if (json is List && json.length == 2 && json[0] is num && json[1] is num) {
      return GeoPoint((json[0] as num).toDouble(), (json[1] as num).toDouble());
    }
    return null;
  }

  final double lat;
  final double lon;
}

/// ok: a full answer. ask: the village name fits more than one village. abstain: we cannot answer safely.
enum DirectionsStatus { ok, ask, abstain }

/// One directions answer.
class DirectionsAnswer {
  const DirectionsAnswer({
    required this.status,
    required this.textHi,
    required this.textEn,
    this.speakHi = '',
    this.speakEn = '',
    this.emergency = false,
    this.confidence = 'low',
    this.village,
    this.centre,
    this.steps = const [],
    this.noteHi,
    this.noteEn,
    this.start,
    this.end,
    this.endApproximate = true,
    this.routeLine = const [],
    this.alternatives = const [],
    this.choices = const [],
  });

  factory DirectionsAnswer.fromJson(Map<String, dynamic> json) {
    final facility = json['facility'];
    final note = json['note'];
    final end = json['end'];
    return DirectionsAnswer(
      status: switch (json['status']) {
        'ok' => DirectionsStatus.ok,
        'ask' => DirectionsStatus.ask,
        _ => DirectionsStatus.abstain,
      },
      textHi: json['textHi']?.toString() ?? '',
      textEn: json['textEn']?.toString() ?? '',
      speakHi: json['speakHi']?.toString() ?? '',
      speakEn: json['speakEn']?.toString() ?? '',
      emergency: json['emergency'] == true,
      confidence: json['confidence']?.toString() ?? 'low',
      village: json['village'] is Map ? DirectionsVillage.fromJson(json['village'] as Map<String, dynamic>) : null,
      // The trip fields (distance, time) sit next to the facility in the reply.
      centre: facility is Map<String, dynamic> ? CentreTrip.fromJson({...json, ...facility}) : null,
      steps: [
        for (final step in json['steps'] as List? ?? const []) DirectionsStep.fromJson(step as Map<String, dynamic>),
      ],
      noteHi: note is Map ? note['hi']?.toString() : null,
      noteEn: note is Map ? note['en']?.toString() : null,
      start: GeoPoint.fromJson(json['start']),
      end: GeoPoint.fromJson(end),
      endApproximate: end is Map ? end['approximate'] != false : true,
      routeLine: [
        for (final point in json['routeLine'] as List? ?? const [])
          if (GeoPoint.fromJson(point) case final GeoPoint p) p,
      ],
      alternatives: [
        for (final centre in json['alternatives'] as List? ?? const [])
          CentreTrip.fromJson(centre as Map<String, dynamic>),
      ],
      choices: [
        for (final village in json['choices'] as List? ?? const [])
          DirectionsVillage.fromJson(village as Map<String, dynamic>),
      ],
    );
  }

  final DirectionsStatus status;

  /// The whole answer as one text. In an emergency it starts with "call 108".
  final String textHi;
  final String textEn;

  /// The same, written for the voice: phone numbers digit by digit, "किलोमीटर" in full.
  final String speakHi;
  final String speakEn;
  final bool emergency;

  /// high, medium or low.
  final String confidence;
  final DirectionsVillage? village;
  final CentreTrip? centre;
  final List<DirectionsStep> steps;

  /// The amber line, when the exact gate is not confirmed.
  final String? noteHi;
  final String? noteEn;
  final GeoPoint? start;
  final GeoPoint? end;

  /// The centre's point is only its village: the map says "लगभग".
  final bool endApproximate;

  /// The road, for the map. Empty when we have no line yet: the map then shows the two points only.
  final List<GeoPoint> routeLine;
  final List<CentreTrip> alternatives;

  /// When [status] is ask: the villages the name fits.
  final List<DirectionsVillage> choices;

  String text({required bool hi}) => hi ? textHi : textEn;

  /// What "सुनें" reads: the voice text, or the shown text from an older server.
  String speech({required bool hi}) {
    final spoken = hi ? speakHi : speakEn;
    return spoken.isNotEmpty ? spoken : text(hi: hi);
  }

  String? note({required bool hi}) => hi ? noteHi : noteEn;
}
