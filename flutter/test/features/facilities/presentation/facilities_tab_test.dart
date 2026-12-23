import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_answer_card.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_map.dart';

import '../../../helpers/test_fakes.dart';
import '../../directions/directions_samples.dart';

void main() {
  late FakeFacilitiesApi api;
  late FakeDeviceLocation location;
  late RecordingChimePlayer chime;
  late List<Uri> opened;
  late FakeDirectionsApi directions;
  final user = UserProfile.fromJson(userJson());

  // In the server's order (A to Z).
  const facilities = [
    Facility(
      id: 'apollo',
      name: 'Apollo Clinic',
      facilityType: 'PRIVATE',
      address: 'Sector 21',
      city: 'Faridabad',
      contactNumber: '0129 4444444',
    ),
    Facility(
      id: 'bk',
      name: 'BK Civil Hospital',
      facilityType: 'District Hospital',
      ownership: 'GOVERNMENT',
      address: 'NIT',
      district: 'Faridabad',
      state: 'Haryana',
      contactNumber: '0129-2222222',
      pmjayListed: true,
    ),
    Facility(id: 'dispensary', name: 'Dispensary 7', facilityType: 'Clinic', city: ''),
    Facility(id: 'esic', name: 'ESIC Hospital', ownership: 'GOVERNMENT'),
  ];

  const scheme = HealthScheme(
    id: 'pmjay',
    name: 'Ayushman Bharat PM-JAY',
    description: 'Cashless treatment at listed hospitals.',
    benefitsDescription: 'Up to ₹5 lakh per family per year.',
    eligibilityCriteria: 'Families listed in SECC 2011.',
    requiredDocuments: ['Aadhaar', 'Ration card'],
    applicationProcess: 'Visit an Ayushman Mitra.',
    officialUrl: 'https://pmjay.gov.in',
    helpline: '14555',
  );

  Future<void> pumpTab(WidgetTester tester, {String lang = 'hi', DateTime? now}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          facilitiesApiProvider.overrideWithValue(api),
          deviceLocationProvider.overrideWithValue(location),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          directoryLinkOpenerProvider.overrideWithValue(opened.add),
          directionsApiProvider.overrideWithValue(directions),
          if (now != null) clockProvider.overrideWithValue(() => now),
          // A real Google map needs the phone: a plain box in its place.
          serviceMapBuilderProvider.overrideWithValue(
            ({required centres, required start, required hi, required youLabel, required approximateLabel}) =>
                SizedBox(key: Key('fake-service-map-${centres.length}')),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: FacilitiesTab())),
      ),
    );
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String key) => tester.getTopLeft(find.byKey(Key(key))).dy;

  /// The phone is in Harphala: the village the app finds by itself (no village question since 21 Dec 2026).
  void atHarphala() {
    location.position = harphalaPhone;
    directions.onLocate = (_) => harphala;
  }

  /// The card under a chat reply, alone, with the Hospitals tab's fakes.
  Future<ProviderContainer> pumpAnswer(WidgetTester tester, String serviceId) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          facilitiesApiProvider.overrideWithValue(api),
          deviceLocationProvider.overrideWithValue(location),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController('hi')),
          directoryLinkOpenerProvider.overrideWithValue(opened.add),
          directionsApiProvider.overrideWithValue(directions),
          serviceMapBuilderProvider.overrideWithValue(
            ({required centres, required start, required hi, required youLabel, required approximateLabel}) =>
                SizedBox(key: Key('fake-service-map-${centres.length}')),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ServiceAnswerCard(serviceId: serviceId)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(ServiceAnswerCard)));
  }

  /// Atali on Dr. Garima's list (23 Dec 2026): its sub-centre, its PHC (Chhainsa) and a nearer PHC (Dayalpur).
  Map<String, dynamic> listedNearby() {
    Map<String, dynamic> offer(String service, String en, List<Map<String, Object>> times, [String when = '']) => {
      'service': service,
      'en': en,
      'hi': en,
      'times': times,
      'whenEn': when,
      'whenHi': when,
    };
    const daily = [1, 2, 3, 4, 5, 6, 7];
    return {
      'facilities': [
        {
          ...centreJson(id: 'FBD-004', pmjayId: null, name: 'Sub-centre Atali', level: 'SHC', minutes: 2, phone: null),
          'services': ['pregnancy', 'tests'],
          'offers': [
            offer('pregnancy', 'ANC and extended health clinic', [
              {
                'days': [6],
                'from': '10:00',
                'to': '12:00',
              },
            ], 'Saturday 10 AM–12 PM'),
            offer('tests', 'Tests at the sub-centre', []),
          ],
          'tests': [
            {'en': 'Blood sugar', 'hi': 'ब्लड शुगर'},
          ],
          'villagesServed': [
            {'en': 'Atali', 'hi': 'अटाली'},
            {'en': 'Maujpur', 'hi': 'मौजपुर'},
          ],
          'under': 'FBD-063',
        },
        {
          ...centreJson(id: 'PHC-2', pmjayId: null, name: 'PHC Dayalpur', level: 'PHC', minutes: 10),
          'services': ['doctor'],
          'offers': [
            offer('doctor', 'General OPD', [
              {'days': daily, 'from': '09:00', 'to': '12:00'},
            ], 'Daily 9 AM–12 PM'),
          ],
        },
        {
          ...centreJson(id: 'FBD-063', pmjayId: null, name: 'PHC Chhainsa', level: 'PHC', minutes: 20),
          'services': ['doctor', 'eye', 'tests'],
          'offers': [
            offer('doctor', 'General OPD', [
              {'days': daily, 'from': '09:00', 'to': '12:00'},
            ], 'Daily 9 AM–12 PM'),
            offer('eye', 'Eye specialist (speciality OPD)', [
              {
                'days': [2],
                'from': '14:00',
                'to': '15:00',
              },
            ], 'Tuesday 2–3 PM'),
            offer('tests', 'Lab tests', []),
          ],
          'tests': [
            {'en': 'Malaria', 'hi': 'मलेरिया'},
          ],
        },
      ],
      'homeCentres': ['FBD-004', 'FBD-063'],
      'services': [
        {'id': 'doctor', 'hi': 'डॉक्टर', 'en': 'Doctor', 'top': true},
        {'id': 'pregnancy', 'hi': 'गर्भावस्था जाँच', 'en': 'Pregnancy check-up', 'top': true},
        {'id': 'eye', 'hi': 'आँख के डॉक्टर', 'en': 'Eye doctor', 'top': true},
        {'id': 'tests', 'hi': 'लैब जाँच', 'en': 'Lab tests', 'top': true},
      ],
      'serviceNote': {
        'hi': 'दिन और समय हमारी स्वास्थ्य टीम की सूची से हैं।',
        'en': 'Days and times are from our health team’s list.',
      },
      'villagePoint': {'lat': 28.32, 'lon': 77.38},
    };
  }

  Map<String, dynamic> serviceNearby() => {
    'facilities': [
      {
        ...centreJson(
          id: 'SC-1',
          pmjayId: null,
          name: 'Sub-centre Mohna',
          nameHi: 'Sub-centre Mohna',
          level: 'SHC',
          minutes: 5,
          phone: null,
        ),
        'services': ['bp_sugar'],
        'point': {'lat': 28.22, 'lon': 77.45, 'approximate': true},
      },
      {
        ...centreJson(id: 'PHC-1', pmjayId: null, name: 'PHC Mohna', nameHi: 'PHC Mohna', level: 'PHC', minutes: 8),
        'services': ['doctor'],
        'point': {'lat': 28.23, 'lon': 77.44, 'approximate': false},
      },
      for (final (i, name) in ['CHC Kurali', 'CHC Tigaon', 'SDH Ballabgarh', 'BK Civil'].indexed)
        {
          ...centreJson(id: 'BIG-$i', pmjayId: null, name: name, nameHi: name, level: 'CHC', minutes: 30 + i * 10),
          'services': ['doctor', 'xray'],
          'point': {'lat': 28.3 + i / 100, 'lon': 77.4, 'approximate': i.isEven},
        },
    ],
    'services': [
      {'id': 'doctor', 'hi': 'डॉक्टर', 'en': 'Doctor'},
      {'id': 'xray', 'hi': 'एक्स-रे', 'en': 'X-ray'},
    ],
    'serviceNote': {'hi': 'जाने से पहले फ़ोन करके पूछ लें।', 'en': 'Call before you go.'},
    'villagePoint': {'lat': 28.22, 'lon': 77.45},
  };

  setUp(() {
    chime = RecordingChimePlayer();
    opened = [];
    directions = FakeDirectionsApi();
    location = FakeDeviceLocation();
    api = FakeFacilitiesApi();
    api.onFacilities = () => const FacilityDirectory(
      scope: DirectoryScope(state: 'Haryana', district: 'Faridabad'),
      facilities: facilities,
    );
    api.onSchemes = () => const SchemeDirectory(
      schemes: [
        scheme,
        HealthScheme(id: 'bare', name: 'Chirayu Haryana'),
      ],
    );
  });

  testWidgets(
    'hospitals: title, area, government first, one row each with call and way (PatientFacilitiesTab.tsx:72-117)',
    (tester) async {
      await pumpTab(tester);

      expect(find.text('अस्पताल व योजनाएँ'), findsOneWidget);
      expect(find.text('Faridabad, Haryana'), findsOneWidget);
      // Not in the PWA: government hospitals only at first; a plain button shows the private one too, then says how
      // to go back.
      expect(find.byKey(const Key('facility-apollo')), findsNothing);
      expect(find.text('निजी (प्राइवेट) अस्पताल भी दिखाएँ (1)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('show-private')));
      await tester.pumpAndSettle();
      expect(find.text('सिर्फ़ सरकारी अस्पताल दिखाएँ'), findsOneWidget);
      // Government first (BK, ESIC), then unknown (Dispensary), then private (Apollo).
      expect(top(tester, 'facility-bk'), lessThan(top(tester, 'facility-esic')));
      expect(top(tester, 'facility-esic'), lessThan(top(tester, 'facility-dispensary')));
      expect(top(tester, 'facility-dispensary'), lessThan(top(tester, 'facility-apollo')));

      Finder inCard(String id, Finder finder) => find.descendant(of: find.byKey(Key('facility-$id')), matching: finder);
      // 21 Dec review: the same row as the centres above: the name, the kind, "Ayushman card" when on the PM-JAY list,
      // and round "Call" and "Way" buttons. No address, no tags.
      expect(inCard('bk', find.text('ज़िला अस्पताल')), findsOneWidget); // "BK Civil Hospital"
      expect(inCard('bk', find.text('आयुष्मान कार्ड से इलाज')), findsOneWidget);
      expect(inCard('bk', find.text('NIT, Faridabad, Haryana')), findsNothing);
      expect(inCard('apollo', find.text('निजी अस्पताल')), findsOneWidget);
      expect(inCard('esic', find.text('आयुष्मान कार्ड से इलाज')), findsNothing);
      expect(find.text('कॉल करें'), findsNWidgets(2));
      expect(find.text('रास्ता'), findsNWidgets(4));
      expect(find.byKey(const Key('facility-call-esic')), findsNothing);

      await tester.tap(find.byKey(const Key('facility-call-apollo')));
      expect(opened, [Uri(scheme: 'tel', path: '0129 4444444')]);
      // No road trip from a village here: Google Maps finds it by its name and town.
      await tester.tap(find.byKey(const Key('facility-way-bk')));
      expect(opened.last.host, 'www.google.com');
      expect(opened.last.queryParameters['destination'], 'BK Civil Hospital, Faridabad, Haryana');
    },
  );

  testWidgets('one search box for both lists: hospitals by name, type, district or city (:62-68)', (tester) async {
    await pumpTab(tester);

    await tester.enterText(find.byKey(const Key('directory-search')), 'hospital');
    await tester.pump();
    expect(find.byKey(const Key('facility-bk')), findsOneWidget);
    expect(find.byKey(const Key('facility-esic')), findsOneWidget);
    expect(find.byKey(const Key('facility-apollo')), findsNothing);

    await tester.enterText(find.byKey(const Key('directory-search')), 'NIT');
    await tester.pump();
    expect(find.text('आपके दर्ज क्षेत्र के लिए अभी कोई स्रोत-समर्थित सुविधा नहीं मिली।'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('directory-search')), 'haryana');
    await tester.tap(find.byKey(const Key('directory-schemes')));
    await tester.pump();
    expect(find.byKey(const Key('scheme-bare')), findsOneWidget);
    expect(find.byKey(const Key('scheme-pmjay')), findsNothing);
  });

  testWidgets('schemes: amber notice, every part of the card, helpline and official link (:121-138)', (tester) async {
    await pumpTab(tester);
    await tester.tap(find.byKey(const Key('directory-schemes')));
    await tester.pump();
    expect(chime.played, ['start']);

    Finder inCard(Finder finder) => find.descendant(of: find.byKey(const Key('scheme-pmjay')), matching: finder);
    expect(find.text('पात्रता के लिए आधिकारिक सत्यापन जरूरी है।'), findsOneWidget); // the notice
    expect(find.text('VERIFY ELIGIBILITY'), findsNWidgets(2));
    expect(inCard(find.text('Cashless treatment at listed hospitals.')), findsOneWidget);
    expect(inCard(find.text('Up to ₹5 lakh per family per year.')), findsOneWidget);
    expect(
      inCard(find.text('पात्रता के लिए आधिकारिक सत्यापन जरूरी है। Families listed in SECC 2011.')),
      findsOneWidget,
    );
    expect(inCard(find.text('जरूरी दस्तावेज: Aadhaar, Ration card')), findsOneWidget);
    expect(inCard(find.text('आवेदन की जानकारी: Visit an Ayushman Mitra.')), findsOneWidget);
    expect(find.byKey(const Key('facility-bk')), findsNothing);

    await tester.tap(find.byKey(const Key('scheme-helpline-pmjay')));
    await tester.tap(find.byKey(const Key('scheme-official-pmjay')));
    expect(opened, [Uri(scheme: 'tel', path: '14555'), Uri.parse('https://pmjay.gov.in')]);
    expect(find.byKey(const Key('scheme-helpline-bare')), findsNothing);
  });

  testWidgets('tapping the selected view still plays the chime; empty lists say so', (tester) async {
    api.onFacilities = () => const FacilityDirectory();
    api.onSchemes = () => const SchemeDirectory();
    await pumpTab(tester);
    expect(find.text('आपके दर्ज क्षेत्र के लिए अभी कोई स्रोत-समर्थित सुविधा नहीं मिली।'), findsOneWidget);
    expect(find.text('Faridabad, Haryana'), findsNothing); // the server sent no area

    await tester.tap(find.byKey(const Key('directory-hospitals')));
    await tester.tap(find.byKey(const Key('directory-schemes')));
    await tester.pump();
    expect(chime.played, ['start', 'start']);
    expect(find.text('आपके राज्य के लिए अभी कोई स्रोत-समर्थित योजना उपलब्ध नहीं है।'), findsOneWidget);
    expect(find.text('पात्रता के लिए आधिकारिक सत्यापन जरूरी है।'), findsOneWidget);
  });

  testWidgets('loading text, then the error card; "फिर कोशिश करें" loads again (:94-100)', (tester) async {
    final gate = Completer<FacilityDirectory>();
    api.onFacilities = () => gate.future;
    await pumpTab(tester);
    expect(find.text('स्रोत-समर्थित जानकारी लोड हो रही है…'), findsOneWidget);

    gate.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.text('अभी अस्पताल और योजना की जानकारी उपलब्ध नहीं है। कृपया बाद में फिर कोशिश करें।'), findsOneWidget);
    expect(find.text('Faridabad, Haryana'), findsOneWidget); // the registered area

    api.onFacilities = () => const FacilityDirectory(facilities: facilities);
    await tester.tap(find.text('फिर कोशिश करें'));
    await tester.pumpAndSettle();
    expect(api.facilityCalls, 2);
    expect(chime.played, isEmpty); // Retry has no chime
    expect(find.byKey(const Key('facility-bk')), findsOneWidget);
  });

  testWidgets('location not allowed: one card says why, and "Allow location" asks Android (no village question)', (
    tester,
  ) async {
    await pumpTab(tester);
    expect(location.asks, contains(true)); // asked once by itself
    expect(find.text('पास का अस्पताल देखने के लिए लोकेशन की अनुमति दें'), findsOneWidget);
    expect(find.textContaining('गाँव बताएँ'), findsNothing);

    location.onAllow = harphalaPhone; // "Allow" this time
    directions.onLocate = (_) => harphala;
    directions.onNearby = (_) => harphalaNearby;
    await tester.tap(find.byKey(const Key('location-fix')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('location-notAllowed')), findsNothing);
    expect(find.text('हरफला से दूरी (आपकी लोकेशन)'), findsOneWidget);
  });

  testWidgets('location off, or "Don\'t allow" for good: the button opens the right settings', (tester) async {
    location.without = LocationProblem.off;
    await pumpTab(tester);
    expect(find.text('फ़ोन की लोकेशन बंद है'), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-fix')));
    expect(location.settingsOpened, [LocationProblem.off]);

    location.without = LocationProblem.blocked;
    await ProviderScope.containerOf(tester.element(find.byType(FacilitiesTab)))
        .read(directionsControllerProvider.notifier)
        .locate();
    await tester.pumpAndSettle();
    expect(find.text('सेटिंग खोलें'), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-fix')));
    expect(location.settingsOpened.last, LocationProblem.blocked);
  });

  testWidgets('"approximate" location only: asks for precise location (it cannot tell villages apart)', (tester) async {
    location.position = const RoundedPosition(28.222, 77.449, accuracyM: 2000);
    directions.onLocate = (_) => harphala;
    await pumpTab(tester);
    expect(find.byKey(const Key('location-rough')), findsOneWidget);
    expect(directions.located, isEmpty); // not sent to find a village
    expect(api.sentNear.last, const RoundedPosition(28.222, 77.449)); // still nearest first, straight-line
  });

  testWidgets('with a village: distance on each card, nearest first, and the way (not in the PWA)', (tester) async {
    atHarphala();
    // ESIC is nearer than BK; ESIC is matched by its name, BK by its PM-JAY id. ESIC's level is not known, so only
    // BK is among the nearest centres with a doctor.
    directions.onNearby = (_) => NearbyCentres.fromJson({
      'facilities': [
        centreJson(
          id: 'FBD-090',
          pmjayId: null,
          name: 'ESIC Hospital',
          level: 'UNKNOWN',
          minutes: 15,
          roadKm: 6,
          distanceHi: '6 किमी',
          timeHi: 'ऑटो से 15 मिनट',
        ),
        centreJson(
          id: 'FBD-084',
          pmjayId: 'bk',
          name: 'B K Hospital',
          minutes: 30,
          roadKm: 17.5,
          distanceHi: '18 किमी',
          timeHi: 'ऑटो से 30 मिनट',
        ),
      ],
    });
    directions.onDirections = (need, facilityId) => harphalaAnswer(emergency: false);
    await pumpTab(tester);
    Finder inCard(String id, String text) => find.descendant(of: find.byKey(Key(id)), matching: find.text(text));

    expect(find.text('हरफला से दूरी (आपकी लोकेशन)'), findsOneWidget);
    // Above the district list: the nearest government centres with a doctor, from our own list.
    expect(find.text('आपके सबसे पास'), findsOneWidget);
    expect(find.byKey(const Key('nearest-hero-FBD-090')), findsNothing);
    expect(find.byKey(const Key('centre-row-FBD-090')), findsNothing);
    expect(
      find.descendant(of: find.byKey(const Key('nearest-hero-FBD-084')), matching: find.textContaining('18 किमी')),
      findsOneWidget,
    );
    expect(inCard('nearest-hero-FBD-084', 'आपके सबसे पास'), findsOneWidget);
    // The list does not show BK again (as "B K Hospital"), and says it holds the other hospitals, nearest first.
    expect(find.text('ज़िले के बाकी अस्पताल'), findsOneWidget);
    expect(find.byKey(const Key('facility-bk')), findsNothing);
    expect(top(tester, 'nearest-hero-FBD-084'), lessThan(top(tester, 'facility-esic')));
    // No road route to the dispensary: hidden once the village is known (17 Dec).
    expect(find.byKey(const Key('facility-dispensary')), findsNothing);
    expect(inCard('facility-esic', '6 किमी'), findsOneWidget);

    // "रास्ता देखें" opens Google Maps: the app has no directions screen of its own (21 Dec).
    await tester.tap(
      find.descendant(of: find.byKey(const Key('nearest-hero-FBD-084')), matching: find.text('रास्ता देखें')),
    );
    expect(opened.last.host, 'www.google.com');
    expect(opened.last.queryParameters['destination'], 'B K Hospital, Faridabad, Haryana');
    // The same from a row in the list.
    await tester.tap(find.byKey(const Key('facility-way-esic')));
    expect(opened.last.queryParameters['destination'], 'ESIC Hospital, Faridabad, Haryana');
    expect(directions.asked, isEmpty);

    // Searching hides the nearest centres, so BK is in the list again.
    await tester.enterText(find.byKey(const Key('directory-search')), 'hospital');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('facility-bk')), findsOneWidget);
    expect(find.text('आपके सबसे पास'), findsNothing);
  });

  testWidgets('find a service: pick X-ray, see only the centres that offer it, on a map, instead of the list', (
    tester,
  ) async {
    atHarphala();
    directions.onNearby = (_) => NearbyCentres.fromJson({
      'facilities': [
        {
          ...centreJson(id: 'PHC-1', pmjayId: null, name: 'PHC Seekri', level: 'PHC', minutes: 8),
          'services': ['doctor'],
          'point': {'lat': 28.25, 'lon': 77.4, 'approximate': true},
        },
        {
          ...centreJson(id: 'FBD-084', pmjayId: 'bk', name: 'B K Hospital', level: 'DH', minutes: 30),
          'services': ['doctor', 'xray'],
          'point': {'lat': 28.39, 'lon': 77.3, 'approximate': false},
        },
      ],
      'services': [
        {'id': 'doctor', 'hi': 'डॉक्टर', 'en': 'Doctor'},
        {'id': 'xray', 'hi': 'एक्स-रे', 'en': 'X-ray'},
      ],
      'serviceNote': {'hi': 'जाने से पहले फ़ोन करके पूछ लें।', 'en': 'Call before you go.'},
      'villagePoint': {'lat': 28.22, 'lon': 77.38},
    });
    await pumpTab(tester);
    Finder inCard(String id, String text) => find.descendant(of: find.byKey(Key(id)), matching: find.text(text));

    // The nearest centre comes first (the answer), then the question, then the other hospitals (21 Dec review).
    expect(find.text('कोई जाँच या इलाज चाहिए?'), findsOneWidget);
    expect(top(tester, 'nearest-hero-PHC-1'), lessThan(top(tester, 'service-finder')));
    expect(find.text('ज़िले के बाकी अस्पताल'), findsOneWidget);

    await tester.tap(find.byKey(const Key('service-xray')));
    await tester.pumpAndSettle();
    expect(chime.played.last, 'start');
    // One row of services instead of the tiles, the chosen one in view.
    expect(find.byKey(const Key('service-chips')), findsOneWidget);
    expect(find.byKey(const Key('service-xray')), findsNothing);
    // The answer first: the nearest centre with X-ray, with "Call" and "Show way".
    expect(inCard('nearest-hero-FBD-084', 'सबसे पास: एक्स-रे'), findsOneWidget);
    expect(top(tester, 'nearest-hero-FBD-084'), lessThan(top(tester, 'service-map')));
    expect(find.byKey(const Key('call-first')), findsOneWidget);
    // PHC Seekri is nearer and has a doctor: the patient is told it has no X-ray.
    expect(find.byKey(const Key('service-passed-over')), findsOneWidget);
    expect(find.byKey(const Key('fake-service-map-1')), findsOneWidget);
    // The PHC has no X-ray; the nearest centres and the district list make way for the answer.
    expect(find.byKey(const Key('centre-row-PHC-1')), findsNothing);
    expect(find.byKey(const Key('nearest-hero-PHC-1')), findsNothing);
    expect(find.text('ज़िले के बाकी अस्पताल'), findsNothing);

    await tester.tap(find.byKey(const Key('hero-way-FBD-084')));
    expect(opened.last.queryParameters['destination'], '28.390000,77.300000');

    // Another service is one tap away; "सभी अस्पताल" goes back to the whole list.
    await tester.tap(find.byKey(const Key('service-chip-doctor')));
    await tester.pumpAndSettle();
    expect(inCard('nearest-hero-PHC-1', 'सबसे पास: डॉक्टर'), findsOneWidget);
    await tester.tap(find.byKey(const Key('service-clear')));
    await tester.pumpAndSettle();
    expect(find.text('ज़िले के बाकी अस्पताल'), findsOneWidget);
    expect(find.byKey(const Key('service-xray')), findsOneWidget);
  });

  testWidgets('under a chat reply: "X-ray kahan?" gets the three nearest with X-ray, the map, and "see all"', (
    tester,
  ) async {
    atHarphala();
    directions.onNearby = (_) => NearbyCentres.fromJson(serviceNearby());
    final container = await pumpAnswer(tester, 'xray');

    expect(find.text('सबसे पास: एक्स-रे'), findsOneWidget);
    // PHC Mohna is nearer and the patient knows it: it has no X-ray.
    expect(find.textContaining('PHC Mohna'), findsOneWidget);
    expect(find.byKey(const Key('service-passed-over')), findsOneWidget);
    expect(find.byKey(const Key('fake-service-map-3')), findsOneWidget);
    expect(find.byKey(const Key('nearest-hero-BIG-0')), findsOneWidget);
    for (final id in ['BIG-1', 'BIG-2']) {
      expect(find.byKey(Key('centre-row-$id')), findsOneWidget);
    }
    expect(find.byKey(const Key('centre-row-BIG-3')), findsNothing, reason: 'three in the chat');
    expect(find.byKey(const Key('call-first')), findsOneWidget);

    await tester.tap(find.byKey(const Key('hero-way-BIG-0')));
    expect(opened.last.queryParameters['destination'], 'CHC Kurali, Faridabad, Haryana');

    expect(find.text('सभी 4 केंद्र नक्शे पर देखें'), findsOneWidget);
    await tester.tap(find.byKey(const Key('service-answer-see-all')));
    expect(container.read(selectedServiceProvider), 'xray');
    expect(container.read(openHospitalsProvider), 1);
  });

  testWidgets(
    'under a chat reply: the nearer centre without the service is said; without location, why and its button',
    (tester) async {
      atHarphala();
      directions.onNearby = (_) => NearbyCentres.fromJson(serviceNearby());
      await pumpAnswer(tester, 'doctor');
      expect(find.byKey(const Key('nearest-hero-PHC-1')), findsOneWidget);
      // The sub-centre is nearer, and has no doctor: said, so the patient does not go there first.
      expect(find.textContaining('Sub-centre Mohna'), findsOneWidget);

      location.position = null; // location not allowed
      await tester.pumpWidget(const SizedBox());
      await pumpAnswer(tester, 'doctor');
      expect(find.byKey(const Key('location-notAllowed')), findsOneWidget);
    },
  );

  testWidgets("a village on Dr. Garima's list: its own sub-centre and PHC first, with when, and each centre's page", (
    tester,
  ) async {
    atHarphala();
    directions.onNearby = (_) => NearbyCentres.fromJson(listedNearby());
    await pumpTab(tester, lang: 'en', now: DateTime(2026, 12, 23, 10)); // a Wednesday, 10 AM
    final home = find.byKey(const Key('home-centres'));
    Finder inHome(String text) => find.descendant(of: home, matching: find.text(text));
    expect(inHome('Health centres for your village'), findsOneWidget);
    expect(inHome('Sub-centre for Harphala'), findsOneWidget);
    expect(inHome('Sub-centre Atali'), findsOneWidget);
    expect(inHome('ANC and extended health clinic'), findsOneWidget);
    expect(inHome('Opens Saturday 10 AM'), findsOneWidget);
    expect(inHome('PHC for Harphala'), findsOneWidget);
    expect(inHome('PHC Chhainsa'), findsOneWidget);
    expect(inHome('Open now · till 12 PM'), findsOneWidget);
    // One big card at the top: the nearer PHC is a row under "Also near you"; the home ones are not shown again.
    expect(find.byKey(const Key('nearest-hero-PHC-2')), findsNothing);
    expect(find.text('Also near you'), findsOneWidget);
    expect(find.byKey(const Key('centre-row-PHC-2')), findsOneWidget);
    expect(find.byKey(const Key('centre-row-FBD-063')), findsOneWidget, reason: 'once, in the home card');
    expect(top(tester, 'home-centres'), lessThan(top(tester, 'service-finder')));

    // The sub-centre's page: when, the villages it serves, and the PHC it comes under, one tap away.
    await tester.tap(find.byKey(const Key('row-open-FBD-004')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('centre-sheet-FBD-004'));
    Finder inSheet(Finder sheet, String text) => find.descendant(of: sheet, matching: find.text(text));
    expect(inSheet(sheet, 'Opens next'), findsOneWidget);
    expect(inSheet(sheet, 'Villages it serves'), findsOneWidget);
    expect(inSheet(sheet, 'Maujpur'), findsOneWidget);
    expect(inSheet(sheet, 'Call to ask the time'), findsOneWidget, reason: 'her list gives no time for its tests');
    await tester.scrollUntilVisible(
      inSheet(sheet, 'Days and times are from our health team’s list.'),
      200,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('centre-sheet-parent')),
      -200,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.byKey(const Key('centre-sheet-parent')));
    await tester.pumpAndSettle();
    final phc = find.byKey(const Key('centre-sheet-FBD-063'));
    expect(inSheet(phc, 'Open here now'), findsOneWidget);
    expect(inSheet(phc, 'General OPD'), findsWidgets);
    final eye = find.byKey(const Key('sheet-offer-eye'));
    expect(find.descendant(of: eye, matching: find.text('Tuesday 2–3 PM')), findsOneWidget);
    expect(find.descendant(of: eye, matching: find.text('Opens Tuesday 2 PM')), findsOneWidget);
    await tester.scrollUntilVisible(
      inSheet(phc, 'Malaria'),
      200,
      scrollable: find.descendant(of: phc, matching: find.byType(Scrollable)).first,
    );
    expect(inSheet(phc, 'Tests done here'), findsOneWidget);
  });

  testWidgets('the nearest centres: only government ones with a doctor, call and way; hidden while searching', (
    tester,
  ) async {
    atHarphala();
    directions.onNearby = (_) => NearbyCentres.fromJson({
      'facilities': [
        centreJson(id: 'SC-1', pmjayId: null, name: 'Sub-centre Bhanakpur', level: 'SHC', minutes: 5),
        centreJson(id: 'PVT-1', pmjayId: null, name: 'Private Clinic', ownership: 'PRIVATE', minutes: 6),
        centreJson(
          id: 'FBD-072',
          pmjayId: null,
          name: 'PHC Seekri',
          nameHi: 'सीकरी प्राथमिक स्वास्थ्य केंद्र',
          level: 'PHC',
          minutes: 10,
        ),
        centreJson(id: 'FBD-083', minutes: 25),
        centreJson(id: 'FBD-084', pmjayId: null, name: 'BK Civil Hospital', level: 'DH', phone: null, minutes: 30),
        centreJson(id: 'FBD-079', pmjayId: null, name: 'CHC Pali', level: 'CHC', minutes: 35),
      ],
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          facilitiesApiProvider.overrideWithValue(api),
          deviceLocationProvider.overrideWithValue(location),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController('hi')),
          directoryLinkOpenerProvider.overrideWithValue(opened.add),
          directionsApiProvider.overrideWithValue(directions),
        ],
        child: const MaterialApp(home: Scaffold(body: FacilitiesTab())),
      ),
    );
    await tester.pumpAndSettle();

    // The nearest one large, the next two as rows.
    expect(find.byKey(const Key('nearest-hero-FBD-072')), findsOneWidget);
    for (final id in ['FBD-083', 'FBD-084']) {
      expect(find.byKey(Key('centre-row-$id')), findsOneWidget);
    }
    for (final id in ['SC-1', 'PVT-1', 'FBD-079']) {
      expect(find.byKey(Key('nearest-hero-$id')), findsNothing);
      expect(find.byKey(Key('centre-row-$id')), findsNothing);
    }
    // The kind of place is not repeated when the name already says it.
    expect(find.textContaining('प्राथमिक स्वास्थ्य केंद्र'), findsOneWidget); // the name only
    expect(find.byKey(const Key('row-call-FBD-084')), findsNothing); // no phone
    expect(find.byKey(const Key('row-way-FBD-084')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hero-call-FBD-072')));
    expect(opened.last, Uri(scheme: 'tel', path: '8168109296'));

    await tester.enterText(find.byKey(const Key('directory-search')), 'BK');
    await tester.pumpAndSettle();
    expect(find.text('आपके सबसे पास'), findsNothing);
  });

  testWidgets('English texts', (tester) async {
    await pumpTab(tester, lang: 'en');
    await tester.tap(find.byKey(const Key('show-private')));
    await tester.pumpAndSettle();
    expect(find.text('Hospitals & Schemes'), findsOneWidget);
    expect(find.text('Hospitals'), findsOneWidget);
    expect(find.text('Government schemes'), findsOneWidget);
    expect(find.text('Search by name'), findsOneWidget);
    expect(find.text('Private hospital'), findsOneWidget);
    expect(find.text('Ayushman card accepted'), findsOneWidget);
    expect(find.text('Call'), findsNWidgets(2));
    expect(find.text('Way'), findsNWidgets(4));
    expect(find.text('Allow location to see the hospital nearest to you'), findsOneWidget);

    await tester.tap(find.byKey(const Key('directory-schemes')));
    await tester.pump();
    expect(find.text('Eligibility requires official verification.'), findsOneWidget);
    expect(find.text('Required documents: Aadhaar, Ration card'), findsOneWidget);
    expect(find.text('How to apply: Visit an Ayushman Mitra.'), findsOneWidget);
    expect(find.text('Official information'), findsOneWidget);
  });

  testWidgets('not in the PWA: with the phone position, nearest first and "about X km"', (tester) async {
    location.position = const RoundedPosition(28.222, 77.449);
    api.onFacilities = () => FacilityDirectory(
      scope: const DirectoryScope(state: 'Haryana', district: 'Faridabad'),
      nearest: api.sentNear.last != null,
      facilities: api.sentNear.last == null
          ? facilities
          : const [
              Facility(
                id: 'near',
                name: 'PHC Mohna',
                facilityType: 'PUBLIC',
                distanceKm: 0.8,
                locationAccuracy: 'PLACE',
              ),
              Facility(id: 'far', name: 'PHC Seekri', facilityType: 'PUBLIC', distanceKm: 12, locationAccuracy: 'AREA'),
            ],
    );

    await pumpTab(tester);

    expect(location.asks, contains(true)); // opening the tab asks "allow location?"
    expect(find.text('Faridabad, Haryana · आपकी लोकेशन से सबसे पास पहले'), findsOneWidget);
    expect(find.textContaining('लगभग 0.8 किमी'), findsOneWidget);
    expect(find.textContaining('लगभग 12 किमी'), findsOneWidget);
    expect(top(tester, 'facility-near'), lessThan(top(tester, 'facility-far')));
  });

  testWidgets('the distance line in English', (tester) async {
    location.position = const RoundedPosition(28.222, 77.449);
    api.onFacilities = () => const FacilityDirectory(
      scope: DirectoryScope(state: 'Haryana', district: 'Faridabad'),
      nearest: true,
      facilities: [
        Facility(id: 'far', name: 'PHC Seekri', facilityType: 'PUBLIC', distanceKm: 2.3, locationAccuracy: 'AREA'),
      ],
    );

    await pumpTab(tester, lang: 'en');

    expect(find.textContaining('About 2.3 km'), findsOneWidget);
    expect(find.text('Faridabad, Haryana · Nearest to your location first'), findsOneWidget);
  });

  group('not in the PWA: distances from the village the phone is in', () {
    const mohna = DirectionsVillage(code: '63582', name: 'Mohna', nameHi: 'मोहना', block: 'Ballabgarh');

    setUp(() {
      location.position = const RoundedPosition(28.222, 77.449);
      api.onFacilities = () => FacilityDirectory(
        scope: const DirectoryScope(state: 'Haryana', district: 'Faridabad'),
        nearest: api.sentNear.last != null,
        facilities: facilities,
      );
    });

    testWidgets('the phone\'s village, said once, and no "nearest to your location"', (tester) async {
      directions.onLocate = (_) => mohna;
      await pumpTab(tester);

      expect(directions.located.last, const RoundedPosition(28.222, 77.449));
      expect(find.text('मोहना से दूरी (आपकी लोकेशन)'), findsOneWidget);
      expect(find.text('Faridabad, Haryana'), findsOneWidget); // one place for the distances, named in the bar
    });

    testWidgets('the phone is in another village later (the app shown again): distances from that one', (tester) async {
      directions.onLocate = (_) => mohna;
      await pumpTab(tester);
      expect(find.text('मोहना से दूरी (आपकी लोकेशन)'), findsOneWidget);

      location.position = harphalaPhone;
      directions.onLocate = (_) => harphala;
      await ProviderScope.containerOf(tester.element(find.byType(FacilitiesTab)))
          .read(directionsControllerProvider.notifier)
          .locate();
      await tester.pumpAndSettle();
      expect(find.text('हरफला से दूरी (आपकी लोकेशन)'), findsOneWidget);
    });

    testWidgets('in the city (no village found): straight-line distances from the phone, and why no village', (
      tester,
    ) async {
      await pumpTab(tester);
      expect(find.text('Faridabad, Haryana · आपकी लोकेशन से सबसे पास पहले'), findsOneWidget);
      expect(find.byKey(const Key('location-outside')), findsOneWidget);
      expect(find.text('आपका गाँव नहीं मिला'), findsOneWidget);
    });
  });
}
