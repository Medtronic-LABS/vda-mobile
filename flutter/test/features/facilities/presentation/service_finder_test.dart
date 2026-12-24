import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_rules.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_finder.dart';

import '../../../helpers/test_fakes.dart';

// "Find a service" (17 Dec 2026 meeting): pick a service, see the government centres that offer it and when: the
// nearest first with its days and times, "Open now" or "Opens Tuesday 2 PM", "Call" and "Show way" (Google Maps), the
// nearest one open today when that one is not, then a map and the others. Which centre offers what, and when, is Dr.
// Garima's list for the pilot area (23 Dec 2026).

/// Wednesday 23 Dec 2026, 10 AM.
final _wednesday10am = DateTime(2026, 12, 23, 10);

const _catalogue = ServiceCatalogue(
  services: [
    CareService(id: 'doctor', hi: 'डॉक्टर', en: 'Doctor', top: true),
    CareService(id: 'pregnancy', hi: 'गर्भावस्था जाँच', en: 'Pregnancy check-up', top: true),
    CareService(id: 'eye', hi: 'आँख के डॉक्टर', en: 'Eye doctor', top: true),
    CareService(id: 'xray', hi: 'एक्स-रे', en: 'X-ray', top: true),
    CareService(id: 'skin', hi: 'त्वचा रोग', en: 'Skin'),
    CareService(id: 'mri', hi: 'MRI', en: 'MRI'),
  ],
  noteHi: 'दिन और समय हमारी स्वास्थ्य टीम की सूची से हैं। छुट्टी के दिन बदल सकते हैं: जाने से पहले फ़ोन करें।',
  noteEn: 'Days and times are from our health team’s list. They may change on holidays: call before you go.',
);

const _daily = [1, 2, 3, 4, 5, 6, 7];
const _monSat = [1, 2, 3, 4, 5, 6];

ServiceOffer _offer(
  String service,
  String en,
  List<ServiceSlot> times, {
  String when = '',
  String hi = '',
  String whenHi = '',
}) => ServiceOffer(service: service, en: en, hi: hi.isEmpty ? en : hi, times: times, whenEn: when, whenHi: whenHi);

CentreTrip _centre(
  String id,
  String name, {
  required String level,
  List<ServiceOffer> offers = const [],
  bool government = true,
  GeoPoint? point,
  bool approximate = true,
  String? phone,
  String distance = '5 km',
}) => CentreTrip(
  id: id,
  name: name,
  nameHi: name,
  distanceHi: distance,
  distanceEn: distance,
  timeHi: '',
  timeEn: '',
  level: level,
  government: government,
  services: [for (final offer in offers) offer.service],
  offerings: offers,
  point: point,
  pointApproximate: approximate,
  phone: phone,
);

final _subCentre = _centre(
  'FBD-004',
  'Sub-centre Atali',
  level: 'SHC',
  offers: [
    _offer('pregnancy', 'ANC and extended health clinic', const [
      ServiceSlot(days: [6], from: 600, to: 720),
    ], when: 'Saturday 10 AM–12 PM'),
  ],
  distance: '1 km',
);
final _phc = _centre(
  'FBD-063',
  'PHC Chhainsa',
  level: 'PHC',
  offers: [
    _offer('doctor', 'General OPD', const [ServiceSlot(days: _daily, from: 540, to: 720)], when: 'Daily 9 AM–12 PM'),
    _offer(
      'eye',
      'Eye specialist (speciality OPD)',
      const [
        ServiceSlot(days: [2], from: 840, to: 900),
      ],
      when: 'Tuesday 2–3 PM',
      hi: 'आँख के विशेषज्ञ (स्पेशलिटी OPD)',
      whenHi: 'मंगलवार, दोपहर 2 से 3 बजे',
    ),
  ],
  point: const GeoPoint(28.25, 77.45),
  approximate: false,
  phone: '01292200000',
  distance: '6 km',
);
// Not on her list: offers nothing in the app, whatever its level.
final _chc = _centre('FBD-091', 'CHC Kurali', level: 'CHC', point: const GeoPoint(28.33, 77.40), distance: '14 km');
final _sdh = _centre(
  'FBD-083',
  'SDH Ballabgarh',
  level: 'SDH',
  offers: [
    _offer('doctor', 'Medicine OPD', const [ServiceSlot(days: _monSat, from: 540, to: 780)], when: 'Mon–Sat 9 AM–1 PM'),
    _offer(
      'eye',
      'Ophthalmology OPD',
      const [ServiceSlot(days: _monSat, from: 540, to: 780)],
      when: 'Mon–Sat 9 AM–1 PM',
      whenHi: 'सोम–शनि, सुबह 9 से दोपहर 1 बजे',
    ),
    _offer('skin', 'Dermatology OPD', const [
      ServiceSlot(days: [2], from: 540, to: 780),
    ], when: 'Tuesday 9 AM–1 PM'),
    _offer('xray', 'X-ray', const []),
  ],
  point: const GeoPoint(28.34, 77.32),
  distance: '20 km',
);
final _private = _centre('FBD-200', 'Some Private Hospital', level: 'UNKNOWN', government: false, distance: '3 km');

class _Harness extends StatefulWidget {
  const _Harness({required this.opened, this.hi = false, this.initial});

  final List<Uri> opened;
  final bool hi;
  final String? initial;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late String? _selected = widget.initial;
  List<CentreTrip>? mapped;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      // The patient's district (Faridabad, Haryana) is added when Google Maps finds a centre by name.
      authControllerProvider.overrideWith(() => SignedInAuthController(UserProfile.fromJson(userJson()))),
      directoryLinkOpenerProvider.overrideWithValue(widget.opened.add),
      languageProvider.overrideWith(() => FixedLanguageController(widget.hi ? 'hi' : 'en')),
      clockProvider.overrideWithValue(() => _wednesday10am),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ServiceFinder(
            catalogue: _catalogue,
            selected: _selected,
            onSelect: (id) => setState(() => _selected = id),
            centres: [_subCentre, _private, _phc, _chc, _sdh],
            start: const GeoPoint(28.22, 77.45),
            hi: widget.hi,
            onOpen: widget.opened.add,
            now: () => _wednesday10am,
            mapBuilder:
                ({required centres, required start, required hi, required youLabel, required approximateLabel}) {
                  mapped = centres;
                  return Container(key: const Key('fake-map'), color: Colors.green);
                },
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('tiles: the first ones and "More"; only services a centre near the village offers', (tester) async {
    await tester.pumpWidget(_Harness(opened: []));
    expect(find.text('Need a test or treatment?'), findsOneWidget);
    expect(find.text('Pick one to see where near you, and when.'), findsOneWidget);
    for (final label in ['Doctor', 'Pregnancy check-up', 'Eye doctor', 'X-ray']) {
      expect(find.text(label), findsOneWidget);
    }
    // Skin is under "More"; no centre near offers an MRI, so there is no tile for it.
    expect(find.text('Skin'), findsNothing);
    expect(find.text('1 more'), findsOneWidget);
    expect(find.text('MRI'), findsNothing);
    await tester.tap(find.byKey(const Key('service-more')));
    await tester.pumpAndSettle();
    expect(find.text('Skin'), findsOneWidget);
    expect(find.text('Show fewer'), findsOneWidget);
    expect(find.text('MRI'), findsNothing);
    expect(find.byKey(const Key('fake-map')), findsNothing);
    expect(find.byKey(const Key('service-chips')), findsNothing);
  });

  testWidgets('picking Eye doctor: the nearest with its day and time, and the nearest one open today', (tester) async {
    await tester.pumpWidget(_Harness(opened: []));
    await tester.tap(find.byKey(const Key('service-eye')));
    await tester.pumpAndSettle();

    // The tiles make way for one row of services, Eye doctor lit up.
    expect(find.byKey(const Key('service-doctor')), findsNothing);
    expect(tester.getSemantics(find.byKey(const Key('service-chip-eye'))), isSemantics(isSelected: true));
    // The answer first: PHC Chhainsa, with her name for the service, its day and time, and when it opens next.
    final hero = find.byKey(const Key('nearest-hero-FBD-063'));
    Finder inHero(String text) => find.descendant(of: hero, matching: find.text(text));
    expect(inHero('Nearest for Eye doctor'), findsOneWidget);
    expect(inHero('PHC Chhainsa'), findsOneWidget);
    expect(inHero('Eye specialist (speciality OPD)'), findsOneWidget);
    expect(inHero('Tuesday 2–3 PM'), findsOneWidget);
    expect(inHero('Opens Tuesday 2 PM'), findsOneWidget);
    expect(inHero('All services and times'), findsOneWidget);
    // It is Wednesday: the SDH's eye OPD is open today, so it is said right under it.
    final sooner = find.byKey(const Key('sooner-FBD-083'));
    expect(find.descendant(of: sooner, matching: find.text('Open today: SDH Ballabgarh (20 km)')), findsOneWidget);
    expect(find.descendant(of: sooner, matching: find.text('Open now · till 1 PM')), findsOneWidget);
    expect(tester.getTopLeft(sooner).dy, lessThan(tester.getTopLeft(find.byKey(const Key('fake-map'))).dy));
    final state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.mapped!.map((c) => c.id), ['FBD-063', 'FBD-083']);
    // Then the others, numbered as on the map, each with its time.
    final row = find.byKey(const Key('centre-row-FBD-083'));
    expect(find.descendant(of: row, matching: find.text('Mon–Sat 9 AM–1 PM')), findsOneWidget);
    // Her list's own line, not a promise.
    expect(find.text(_catalogue.noteEn), findsOneWidget);
  });

  testWidgets('X-ray: only the SDH has it; no time on her list, so "call to ask"; the PHC on the way is said', (
    tester,
  ) async {
    await tester.pumpWidget(_Harness(opened: [], initial: 'xray'));
    final hero = find.byKey(const Key('nearest-hero-FBD-083'));
    expect(find.descendant(of: hero, matching: find.text('Call to ask the time')), findsOneWidget);
    expect(find.descendant(of: hero, matching: find.textContaining('Open')), findsNothing);
    // A centre not on her list (CHC Kurali) and a private hospital never match.
    expect(find.byKey(const Key('centre-row-FBD-091')), findsNothing);
    expect(find.byKey(const Key('centre-row-FBD-200')), findsNothing);
    // The PHC is nearer and has a doctor, so the patient would go there first: it says it has no X-ray.
    expect(find.text('PHC Chhainsa (6 km) does not have this service.'), findsOneWidget);
    expect(find.byKey(const Key('sooner-FBD-083')), findsNothing);
  });

  testWidgets('another service is one tap away, and "All hospitals" goes back to the tiles', (tester) async {
    await tester.pumpWidget(_Harness(opened: [], initial: 'xray'));
    expect(find.byKey(const Key('fake-map')), findsOneWidget);
    await tester.tap(find.byKey(const Key('service-chip-eye')));
    await tester.pumpAndSettle();
    expect(find.text('Nearest for Eye doctor'), findsOneWidget);

    // The row has scrolled to show Eye doctor: back to its start for "All hospitals".
    await tester.ensureVisible(find.byKey(const Key('service-clear')));
    await tester.tap(find.byKey(const Key('service-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fake-map')), findsNothing);
    expect(find.byKey(const Key('service-eye')), findsOneWidget);
  });

  testWidgets('the others are numbered as the pins: 1 is the nearest, at the top', (tester) async {
    await tester.pumpWidget(_Harness(opened: [], initial: 'doctor'));
    expect(find.byKey(const Key('nearest-hero-FBD-063')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('centre-row-FBD-083')), matching: find.text('2')), findsOneWidget);
    // The PHC's OPD runs every day 9 to 12: open now, on a Wednesday at 10.
    expect(find.text('Open now · till 12 PM'), findsOneWidget);
    expect(find.byKey(const Key('sooner-FBD-083')), findsNothing, reason: 'the nearest is open today');
  });

  testWidgets('Google Maps gets the exact point when we know the building, else the name and district', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(_Harness(opened: opened, initial: 'doctor'));
    await tester.tap(find.byKey(const Key('hero-way-FBD-063')));
    await tester.ensureVisible(find.byKey(const Key('row-way-FBD-083')));
    await tester.tap(find.byKey(const Key('row-way-FBD-083')));
    expect(opened, hasLength(2));
    expect(opened[0].host, 'www.google.com');
    expect(opened[0].queryParameters, {'api': '1', 'destination': '28.250000,77.450000'});
    expect(opened[1].queryParameters['destination'], 'SDH Ballabgarh, Faridabad, Haryana');
    // Never where the patient is: Google Maps on the phone adds that itself.
    for (final uri in opened) {
      expect(uri.queryParameters.containsKey('origin'), isFalse);
    }
  });

  testWidgets('a centre with a phone number can be called; without one, only "Way"', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(_Harness(opened: opened, initial: 'doctor'));
    await tester.tap(find.byKey(const Key('hero-call-FBD-063')));
    expect(opened.single, Uri(scheme: 'tel', path: '01292200000'));
    expect(find.byKey(const Key('row-call-FBD-083')), findsNothing, reason: 'no number for this one');
    expect(find.byKey(const Key('row-way-FBD-083')), findsOneWidget);
  });

  testWidgets('"All services and times" opens the centre\'s page: open now, grouped, with when', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_Harness(opened: [], initial: 'eye'));
    await tester.tap(find.byKey(const Key('hero-details-FBD-063')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('centre-sheet-FBD-063'));
    Finder inSheet(String text) => find.descendant(of: sheet, matching: find.text(text));
    expect(inSheet('PHC Chhainsa'), findsOneWidget);
    expect(inSheet('Open here now'), findsOneWidget);
    expect(inSheet('Doctors and clinics'), findsOneWidget);
    final eye = find.byKey(const Key('sheet-offer-eye'));
    expect(find.descendant(of: eye, matching: find.text('Eye specialist (speciality OPD)')), findsOneWidget);
    expect(find.descendant(of: eye, matching: find.text('Opens Tuesday 2 PM')), findsOneWidget);
    // No list note in this harness's directions state: the plain "call before you go".
    await tester.scrollUntilVisible(
      inSheet('Call before you go: the service may not run every day.'),
      200,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.byKey(const Key('centre-sheet-close')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });

  testWidgets('in Hindi', (tester) async {
    await tester.pumpWidget(_Harness(opened: [], hi: true));
    expect(find.text('कोई जाँच या इलाज चाहिए?'), findsOneWidget);
    expect(find.text('और 1 सेवाएँ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('service-eye')));
    await tester.pumpAndSettle();
    expect(find.text('कोई जाँच या इलाज चाहिए?'), findsNothing);
    expect(find.text('सबसे पास: आँख के डॉक्टर'), findsOneWidget);
    expect(find.text('आँख के विशेषज्ञ (स्पेशलिटी OPD)'), findsOneWidget);
    expect(find.text('मंगलवार, दोपहर 2 से 3 बजे'), findsOneWidget);
    expect(find.text('मंगलवार दोपहर 2 बजे खुलेगा'), findsOneWidget);
    expect(find.text('आज खुला मिलेगा: SDH Ballabgarh (20 km)'), findsOneWidget);
    expect(find.text('अभी खुला है · दोपहर 1 बजे तक'), findsWidgets);
    expect(find.text('सभी अस्पताल'), findsOneWidget);
    expect(find.text('रास्ता देखें'), findsOneWidget);
    expect(find.text('सभी सेवाएँ और समय'), findsWidgets);
    expect(find.text(_catalogue.noteHi), findsOneWidget);
  });

  testWidgets('no "passed over" line when the nearest one offers it', (tester) async {
    await tester.pumpWidget(_Harness(opened: [], initial: 'pregnancy'));
    expect(find.byKey(const Key('nearest-hero-FBD-004')), findsOneWidget);
    expect(find.byKey(const Key('service-passed-over')), findsNothing);
  });

  testWidgets('a doctor: the sub-centre on the way has none, and says so', (tester) async {
    await tester.pumpWidget(_Harness(opened: [], initial: 'doctor'));
    expect(find.text('Sub-centre Atali (1 km) does not have this service.'), findsOneWidget);
  });

  testWidgets('no tiles at all when no centre near the village is on her list', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ServiceFinder(
          catalogue: _catalogue,
          selected: null,
          onSelect: (_) {},
          centres: [_chc, _private],
          start: null,
          hi: false,
          onOpen: (_) {},
          mapBuilder: ({required centres, required start, required hi, required youLabel, required approximateLabel}) =>
              const SizedBox(),
        ),
      ),
    );
    expect(find.text('Need a test or treatment?'), findsNothing);
  });

  group('the service asked for in a chat question', () {
    test('Hindi, Hinglish and English, when the patient asks where or to get it done', () {
      expect(serviceInQuestion('एक्स-रे कहाँ होगा?'), 'xray');
      expect(serviceInQuestion('x ray kaha hota hai'), 'xray');
      expect(serviceInQuestion('Where can I get an ultrasound?'), 'ultrasound');
      expect(serviceInQuestion('सोनोग्राफी करानी है'), 'ultrasound');
      expect(serviceInQuestion('दाँत दिखाना है'), 'teeth');
      expect(serviceInQuestion('aankh ka doctor kahan milega'), 'eye');
      expect(serviceInQuestion('BP check kahan hoga'), 'bp_sugar');
      expect(serviceInQuestion('ECG kahan hota hai paas mein'), 'ecg');
      expect(serviceInQuestion('डिलीवरी के लिए कहाँ जाएँ'), 'delivery');
      expect(serviceInQuestion('गर्भावस्था की जाँच कहाँ होगी'), 'pregnancy');
      expect(serviceInQuestion('lady doctor kahan milegi'), 'women');
      expect(serviceInQuestion('bachchon ke doctor kahan hain'), 'child');
      expect(serviceInQuestion('हड्डी के डॉक्टर कहाँ मिलेंगे'), 'bones');
      expect(serviceInQuestion('malaria ki jaanch kahan hogi'), 'tests');
      expect(serviceInQuestion('MRI kahan hota hai'), 'mri');
    });

    test('the most specific service wins', () {
      expect(serviceInQuestion('operation se delivery kahan hoti hai'), 'csection');
      expect(serviceInQuestion('pregnancy mein ultrasound kahan hoga'), 'ultrasound');
      expect(serviceInQuestion('आँख के डॉक्टर कहाँ मिलेंगे'), 'eye');
    });

    test('not on her list, or not a place question: nothing', () {
      // Bites are not on Dr. Garima's list (23 Dec 2026): the chat answers them, with 108 when it is an emergency.
      expect(serviceInQuestion('बच्चे को कुत्ते ने काट लिया'), isNull);
      expect(serviceInQuestion('saanp ne kaat liya'), isNull);
      expect(serviceInQuestion('मेरा BP 150/95 है, क्या करूँ?'), isNull);
      expect(serviceInQuestion('sugar ki dawai kab leni hai'), isNull);
      expect(serviceInQuestion('Namaste'), isNull);
      expect(serviceInQuestion(''), isNull);
    });
  });

  test('at most ten centres are shown', () {
    final many = [
      for (var i = 0; i < 25; i++)
        _centre('C$i', 'Centre $i', level: 'SHC', offers: [_offer('bp_sugar', 'NCD clinic', const [])]),
    ];
    expect(ServiceFinder.offering(many, 'bp_sugar'), hasLength(10));
    expect(ServiceFinder.offering(many, 'bp_sugar').first.id, 'C0');
  });
}
