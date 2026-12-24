import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/nearest_centre_card.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';

import '../../../helpers/test_fakes.dart';
import '../directions_samples.dart';

/// The card under a chat reply and in the emergency card: the nearest centre with "Call" and "Show way". The way
/// itself opens in Google Maps: the app has no directions screen of its own (removed 21 Dec 2026).
void main() {
  late FakeDirectionsApi api;
  late List<Uri> opened;
  late FakeDeviceLocation location;
  final user = UserProfile.fromJson(userJson());

  setUp(() {
    api = FakeDirectionsApi();
    opened = [];
    // The phone is in Harphala, location allowed: the village is found by itself (no village question, 21 Dec).
    location = FakeDeviceLocation(harphalaPhone);
    api.onLocate = (_) => harphala;
    api.onNearby = (_) => harphalaNearby;
    api.onDirections = (need, facilityId) => harphalaAnswer(emergency: need == DirectionsNeed.emergency);
  });

  /// [settle] false: for a reply still on its way (settling would run past [NearestCentreCard.wait]).
  Future<void> pump(
    WidgetTester tester, {
    DirectionsNeed need = DirectionsNeed.emergency,
    String lang = 'hi',
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          directionsApiProvider.overrideWithValue(api),
          deviceLocationProvider.overrideWithValue(location),
          directoryLinkOpenerProvider.overrideWithValue(opened.add),
        ],
        child: MaterialApp(
          home: Scaffold(body: NearestCentreCard(need: need)),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  testWidgets('names the nearest centre with its distance, "Call" and "Show way" in plain words', (tester) async {
    await pump(tester, need: DirectionsNeed.hospital);
    final card = find.byKey(const Key('nearest-hospital'));
    expect(find.descendant(of: card, matching: find.text('सबसे पास का सरकारी अस्पताल')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('12 किमी')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('कॉल करें')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('रास्ता देखें')), findsOneWidget);
    expect(api.asked.single.need, DirectionsNeed.hospital);
  });

  testWidgets('"Call" dials the centre; "Show way" opens Google Maps with the centre only', (tester) async {
    await pump(tester, need: DirectionsNeed.hospital);
    await tester.tap(find.byKey(const Key('hero-call-FBD-083')));
    await tester.tap(find.byKey(const Key('hero-way-FBD-083')));
    expect(opened.first, Uri(scheme: 'tel', path: '8168109296'));
    final way = opened.last;
    expect(way.host, 'www.google.com');
    expect(way.path, '/maps/dir/');
    // No point we trust for this centre: Google finds it by name and district. The patient's place is not sent.
    expect(way.queryParameters, {'api': '1', 'destination': 'Sub-Divisional Hospital Ballabgarh, Faridabad, Haryana'});
  });

  testWidgets('no phone number: only "Show way"', (tester) async {
    api.onDirections = (need, facilityId) => harphalaAnswer(emergency: false, phone: null);
    await pump(tester, need: DirectionsNeed.hospital);
    expect(find.byKey(const Key('hero-call-FBD-083')), findsNothing);
    expect(find.byKey(const Key('hero-way-FBD-083')), findsOneWidget);
  });

  testWidgets('while it loads it says so; if it fails it shows nothing, and does not ask again', (tester) async {
    final reply = Completer<DirectionsAnswer>();
    api.onDirections = (need, facilityId) => reply.future;
    await pump(tester, need: DirectionsNeed.hospital, settle: false);
    expect(find.byKey(const Key('nearest-loading-hospital')), findsOneWidget);
    reply.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-loading-hospital')), findsNothing);
    expect(find.byKey(const Key('nearest-hospital')), findsNothing);
    expect(api.asked, hasLength(1));
  });

  testWidgets('never stuck on "loading": it gives up quietly after ${NearestCentreCard.wait.inSeconds} s', (
    tester,
  ) async {
    api.onDirections = (need, facilityId) => Completer<DirectionsAnswer>().future; // never answers
    await pump(tester, need: DirectionsNeed.hospital, settle: false);
    expect(find.byKey(const Key('nearest-loading-hospital')), findsOneWidget);
    await tester.pump(NearestCentreCard.wait);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-loading-hospital')), findsNothing);
  });

  testWidgets('location not allowed: why, and "Allow location"; once allowed, the nearest from the phone\'s village', (
    tester,
  ) async {
    location.position = null;
    await pump(tester, need: DirectionsNeed.hospital);
    expect(find.byKey(const Key('location-notAllowed')), findsOneWidget);
    expect(find.text('पास का अस्पताल देखने के लिए लोकेशन की अनुमति दें'), findsOneWidget);
    expect(find.text('लोकेशन सिर्फ़ आपका गाँव जानने के लिए ली जाती है।'), findsOneWidget);
    expect(api.asked, isEmpty);

    location.onAllow = harphalaPhone;
    await tester.tap(find.byKey(const Key('location-fix')));
    await tester.pumpAndSettle();
    expect(location.asks.last, isTrue); // Android's "allow location?" on the patient's tap
    expect(find.byKey(const Key('nearest-hospital')), findsOneWidget);
    expect(api.asked.last.villageCode, '63510');
  });

  testWidgets('while the phone\'s place is being found it says so, and then the centre', (tester) async {
    final village = Completer<DirectionsVillage?>();
    api.onLocate = (_) => village.future;
    await pump(tester, need: DirectionsNeed.hospital, settle: false);
    expect(find.text('आपकी जगह देख रहे हैं…'), findsOneWidget);
    village.complete(harphala);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-hospital')), findsOneWidget);
  });

  testWidgets('not in a village we cover: says so, with "Try again"', (tester) async {
    api.onLocate = (_) => null;
    await pump(tester, need: DirectionsNeed.hospital, lang: 'en');
    expect(find.text('Your village was not found'), findsOneWidget);
    expect(find.text('Distances are shown only for villages in Faridabad district for now.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('English texts', (tester) async {
    await pump(tester, need: DirectionsNeed.hospital, lang: 'en');
    expect(find.text('Sub-Divisional Hospital Ballabgarh'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Show way'), findsOneWidget);
  });
}
