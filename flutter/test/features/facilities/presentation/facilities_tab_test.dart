import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeFacilitiesApi api;
  late RecordingChimePlayer chime;
  late List<Uri> opened;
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

  Future<void> pumpTab(WidgetTester tester, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          facilitiesApiProvider.overrideWithValue(api),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          directoryLinkOpenerProvider.overrideWithValue(opened.add),
        ],
        child: const MaterialApp(home: Scaffold(body: FacilitiesTab())),
      ),
    );
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String key) => tester.getTopLeft(find.byKey(Key(key))).dy;

  setUp(() {
    chime = RecordingChimePlayer();
    opened = [];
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

  testWidgets('hospitals: title, area, government first, tags, address and call (PatientFacilitiesTab.tsx:72-117)', (
    tester,
  ) async {
    await pumpTab(tester);

    expect(find.text('अस्पताल व योजनाएँ'), findsOneWidget);
    expect(find.text('Faridabad, Haryana'), findsOneWidget);
    // Government first (BK, ESIC), then unknown (Dispensary), then private (Apollo).
    expect(top(tester, 'facility-bk'), lessThan(top(tester, 'facility-esic')));
    expect(top(tester, 'facility-esic'), lessThan(top(tester, 'facility-dispensary')));
    expect(top(tester, 'facility-dispensary'), lessThan(top(tester, 'facility-apollo')));

    Finder inCard(String id, Finder finder) => find.descendant(of: find.byKey(Key('facility-$id')), matching: finder);
    expect(inCard('bk', find.text('सरकारी')), findsOneWidget);
    expect(inCard('bk', find.text('PM-JAY सूचीबद्ध')), findsOneWidget);
    expect(inCard('bk', find.text('NIT, Faridabad, Haryana')), findsOneWidget);
    expect(inCard('apollo', find.text('निजी')), findsOneWidget);
    expect(inCard('dispensary', find.text('Clinic')), findsOneWidget);
    // No facility type from the server: no tag, even though it is a government hospital.
    expect(inCard('esic', find.text('सरकारी')), findsNothing);
    expect(find.text('कॉल करें'), findsNWidgets(2));
    expect(find.byKey(const Key('facility-call-esic')), findsNothing);

    await tester.tap(find.byKey(const Key('facility-call-apollo')));
    expect(opened, [Uri(scheme: 'tel', path: '0129 4444444')]);
  });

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

  testWidgets('English texts', (tester) async {
    await pumpTab(tester, lang: 'en');
    expect(find.text('Hospitals & Schemes'), findsOneWidget);
    expect(find.text('Hospitals'), findsOneWidget);
    expect(find.text('Government schemes'), findsOneWidget);
    expect(find.text('Search by name'), findsOneWidget);
    expect(find.text('Government'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.text('PM-JAY listed'), findsOneWidget);
    expect(find.text('Call facility'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('directory-schemes')));
    await tester.pump();
    expect(find.text('Eligibility requires official verification.'), findsOneWidget);
    expect(find.text('Required documents: Aadhaar, Ration card'), findsOneWidget);
    expect(find.text('How to apply: Visit an Ayushman Mitra.'), findsOneWidget);
    expect(find.text('Official information'), findsOneWidget);
  });
}
