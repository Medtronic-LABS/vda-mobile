import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';
import 'package:sehat_saathi/features/prescriptions/presentation/rx_prescription_home.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakePrescriptionCamera camera;
  late FakeRxApi api;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpHome(WidgetTester tester, {String lang = 'hi', bool locked = true}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          authServiceProvider.overrideWithValue(FakeAuthService()),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          prescriptionCameraProvider.overrideWithValue(camera),
          prescriptionPhotoFileProvider.overrideWithValue(instantPhotoFile),
          rxApiProvider.overrideWithValue(api),
          rxApprovalStoreProvider.overrideWithValue(MemoryRxApprovalStore()),
        ],
        child: MaterialApp(
          home: Scaffold(body: RxPrescriptionHome(locked: locked)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tapKey(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> checkStatus(WidgetTester tester) async {
    await ProviderScope.containerOf(tester.element(key('rx-home'))).read(rxStatusControllerProvider.notifier).refresh();
    await tester.pumpAndSettle();
  }

  setUp(() {
    camera = FakePrescriptionCamera();
    api = FakeRxApi(approved: false);
  });

  testWidgets('locked: the lock message, tips and the big "Take photo" button, in Hindi', (tester) async {
    await pumpHome(tester);
    expect(find.text('पर्चे की फ़ोटो भेजें'), findsOneWidget);
    expect(key('rx-locked'), findsOneWidget);
    expect(find.textContaining('सेहत साथी चैट, दवाइयाँ और रिमाइंडर खुलेंगे'), findsOneWidget);
    expect(find.text('पूरा पर्चा फ़ोटो में आए, रोशनी अच्छी हो।'), findsOneWidget);
    expect(find.text('फ़ोटो लें'), findsOneWidget);
    expect(key('rx-status'), findsNothing, reason: 'no photo yet, nothing checked');
  });

  testWidgets('not locked: no lock message', (tester) async {
    await pumpHome(tester, locked: false);
    expect(key('rx-locked'), findsNothing);
  });

  testWidgets('take, check, send: "Photo received" and the status shows it waiting', (tester) async {
    camera.next = cameraJpeg();
    api.onUpload = (_) {
      api.onStatus = () => RxStatus(
        approved: false,
        photos: [RxRecentPhoto(id: 7, uploadedAt: DateTime.utc(2026, 12, 26, 4, 32), state: RxPhotoState.received)],
      );
      return const RxUploaded(7);
    };
    await pumpHome(tester);
    await tapKey(tester, 'rx-take-photo');
    expect(key('rx-preview'), findsOneWidget);
    expect(find.text('क्या पूरा पर्चा साफ़ दिख रहा है?'), findsOneWidget);
    expect(api.uploads, isEmpty);

    await tapKey(tester, 'rx-send');
    expect(api.uploads, hasLength(1));
    expect(find.text('फ़ोटो मिल गई। आपकी ANM इसे जाँचेंगी।'), findsOneWidget);
    expect(key('rx-preview'), findsNothing);
    expect(find.text('जाँच का इंतज़ार'), findsOneWidget);
    expect(find.text('26/12 10:02'), findsOneWidget);
  });

  testWidgets('not clear: the reason for each problem and "Take a clearer photo"', (tester) async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => const RxRetake([RxPhotoProblem.blurred, RxPhotoProblem.tooSmall]);
    await pumpHome(tester);
    await tapKey(tester, 'rx-take-photo');
    await tapKey(tester, 'rx-send');
    expect(key('rx-retake'), findsOneWidget);
    expect(find.text('फ़ोटो साफ़ नहीं है। कृपया दोबारा लें।'), findsOneWidget);
    expect(find.text('फ़ोटो धुंधली है। फ़ोन स्थिर रखकर फिर से लें।'), findsOneWidget);
    expect(find.text('पर्चा बहुत छोटा दिख रहा है। फ़ोन पास लाएँ।'), findsOneWidget);
    expect(find.text('साफ़ फ़ोटो लें'), findsOneWidget);
  });

  testWidgets('no connection: the message, and the photo stays to send again', (tester) async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => throw const RxApiException(RxFailure.network);
    await pumpHome(tester);
    await tapKey(tester, 'rx-take-photo');
    await tapKey(tester, 'rx-send');
    expect(find.text('फ़ोटो नहीं भेजी जा सकी। इंटरनेट देखकर दोबारा कोशिश करें।'), findsOneWidget);
    expect(key('rx-preview'), findsOneWidget);
    expect(key('rx-send'), findsOneWidget);
  });

  testWidgets('the health team asked for a clearer photo: the status says so and the button too', (tester) async {
    api.onStatus = () => RxStatus(
      approved: false,
      photos: [
        RxRecentPhoto(
          uploadedAt: DateTime.utc(2026, 12, 26, 6),
          state: RxPhotoState.sendClearer,
          note: 'Doctor\'s signature is not visible',
        ),
        RxRecentPhoto(uploadedAt: DateTime.utc(2026, 12, 25, 6), state: RxPhotoState.received),
      ],
    );
    await pumpHome(tester);
    await checkStatus(tester);
    expect(find.text('कृपया अपने पर्चे की साफ़ फ़ोटो फिर से भेजें।'), findsOneWidget);
    expect(find.text("ANM का संदेश: Doctor's signature is not visible"), findsOneWidget);
    expect(find.text('साफ़ फ़ोटो लें'), findsOneWidget);
    expect(key('rx-recent'), findsOneWidget);
    expect(find.text('आपकी फ़ोटो'), findsOneWidget);
  });

  testWidgets('a failed check says so, keeps "Check again", and the next check works', (tester) async {
    api.onStatus = () => throw const RxApiException(RxFailure.network);
    await pumpHome(tester);
    await checkStatus(tester);
    expect(key('rx-status-failed'), findsOneWidget);

    api.onStatus = () => const RxStatus(approved: false, photos: [RxRecentPhoto(state: RxPhotoState.talkToAnm)]);
    await tapKey(tester, 'rx-check-again');
    expect(key('rx-status-failed'), findsNothing);
    expect(find.text('ANM से बात करें'), findsOneWidget);
    expect(key('rx-anm-note'), findsNothing, reason: 'no note from the ANM, no note line');
  });

  testWidgets('108 is one tap away', (tester) async {
    await pumpHome(tester);
    await tapKey(tester, 'rx-emergency');
    expect(key('dial-108'), findsOneWidget);
  });

  testWidgets('English', (tester) async {
    camera.next = cameraJpeg();
    api.onUpload = (_) => const RxRetake([RxPhotoProblem.tooBright]);
    await pumpHome(tester, lang: 'en');
    expect(find.text('Send a photo of your prescription'), findsOneWidget);
    expect(find.text('First, send your prescription'), findsOneWidget);
    await tapKey(tester, 'rx-take-photo');
    expect(find.text('Can you see the whole prescription clearly?'), findsOneWidget);
    await tapKey(tester, 'rx-send');
    expect(find.text('The photo is too bright. Avoid direct light on the prescription.'), findsOneWidget);
    expect(find.text('Take a clearer photo'), findsOneWidget);
  });
}
