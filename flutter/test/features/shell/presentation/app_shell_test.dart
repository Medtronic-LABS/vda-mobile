import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/shell/presentation/app_shell.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';

import '../../../helpers/test_fakes.dart';
import '../../directions/directions_samples.dart';

class _FixedLanguage extends LanguageController {
  _FixedLanguage(this.initial);

  final String initial;

  @override
  String build() => initial;
}

void main() {
  late RecordingChimePlayer chime;
  late FakeAuthService auth;
  late FakeFacilitiesApi facilities;
  late FakeVoiceRecorder recorder;
  late FakeDeviceLocation location;
  late FakeDirectionsApi directions;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpShell(WidgetTester tester, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chimePlayerProvider.overrideWithValue(chime),
          authServiceProvider.overrideWithValue(auth),
          facilitiesApiProvider.overrideWithValue(facilities),
          deviceLocationProvider.overrideWithValue(location),
          directionsApiProvider.overrideWithValue(directions),
          voiceRecorderProvider.overrideWithValue(recorder),
          languageProvider.overrideWith(() => _FixedLanguage(lang)),
          rxStatusControllerProvider.overrideWith(FixedRxStatusController.new),
        ],
        child: MaterialApp(home: AppShell(user: user)),
      ),
    );
  }

  setUp(() {
    chime = RecordingChimePlayer();
    auth = FakeAuthService();
    facilities = FakeFacilitiesApi();
    recorder = FakeVoiceRecorder();
    location = FakeDeviceLocation();
    directions = FakeDirectionsApi();
  });

  testWidgets('shows the four live tabs with the PWA Hindi labels, chat first', (tester) async {
    await pumpShell(tester);
    expect(find.text('सेहत साथी'), findsNWidgets(2)); // tab label + chat page title
    expect(find.text('दवाइयां'), findsOneWidget);
    expect(find.text('अस्पताल व योजनाएं'), findsOneWidget);
    expect(find.text('प्रोफाइल'), findsOneWidget);
    expect(find.text('मेरी रिपोर्ट'), findsNothing); // Reports is switched off in the PWA too
  });

  testWidgets('English labels match the PWA', (tester) async {
    await pumpShell(tester, lang: 'en');
    expect(find.text('Medicines'), findsOneWidget);
    expect(find.text('Facilities & Schemes'), findsOneWidget);
    expect(find.text('ABHA Profile'), findsOneWidget);
  });

  testWidgets('tapping a tab switches the page and plays the start chime', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('tab-reminders')));
    await tester.pumpAndSettle();
    expect(find.text('मेरी दवाइयां व रिमाइंडर'), findsOneWidget); // the real Medicines tab
    expect(chime.played, ['start']);
  });

  testWidgets('opening another tab stops a voice recording, as the PWA removes the chat tab', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('chat-mic')));
    await tester.pump();
    await tester.pump();
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-reminders')));
    await tester.pump();
    await tester.pump();
    expect(recorder.calls, ['start', 'cancel']);
    await tester.tap(find.byKey(const Key('tab-vda')));
    await tester.pumpAndSettle();
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsNothing);
  });

  testWidgets('the profile tab opens the real Profile screen', (tester) async {
    await pumpShell(tester);
    expect(find.text('मेरी प्रोफ़ाइल'), findsNothing); // built only while open, as in the PWA
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('मेरी प्रोफ़ाइल'), findsOneWidget);
    expect(find.text('+91 9876543210'), findsOneWidget);
  });

  testWidgets('no warning banner when the login was saved securely', (tester) async {
    await pumpShell(tester);
    expect(find.textContaining('सुरक्षित रूप से सेव नहीं हो पाया'), findsNothing);
  });

  testWidgets('shows the Hindi warning banner when the login could not be saved securely', (tester) async {
    auth.persisted = false;
    await pumpShell(tester);
    expect(find.textContaining('सुरक्षित रूप से सेव नहीं हो पाया'), findsOneWidget);
  });

  group('prescription status checks and banner (App.tsx:722-748, 1359-1367)', () {
    late FakePrescriptionApi prescriptions;
    late MemoryPrescriptionStatusStore statusStore;
    late FakeRxApi rxApi;
    const approvedHi = 'कम्युनिटी हेल्थ ऑफिसर (CHO) ने आपकी पर्ची मंज़ूर कर दी है। दवाइयाँ देखें और रिमाइंडर सेट करें।';

    setUp(() {
      prescriptions = FakePrescriptionApi();
      statusStore = MemoryPrescriptionStatusStore();
      rxApi = FakeRxApi(); // a CHO has approved the prescription
    });

    /// The shell for a signed-in patient whose chat session ('session-1') gets created.
    Future<void> pumpSignedIn(WidgetTester tester, {String lang = 'hi'}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chimePlayerProvider.overrideWithValue(chime),
            authServiceProvider.overrideWithValue(auth),
            authControllerProvider.overrideWith(() => SignedInAuthController(user)),
            chatApiProvider.overrideWithValue(FakeChatApi()),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            prescriptionApiProvider.overrideWithValue(prescriptions),
            prescriptionStatusStoreProvider.overrideWithValue(statusStore),
            reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
            facilitiesApiProvider.overrideWithValue(facilities),
            deviceLocationProvider.overrideWithValue(location),
            directionsApiProvider.overrideWithValue(directions),
            languageProvider.overrideWith(() => _FixedLanguage(lang)),
            rxApiProvider.overrideWithValue(rxApi),
            rxApprovalStoreProvider.overrideWithValue(MemoryRxApprovalStore()),
          ],
          child: MaterialApp(home: AppShell(user: user)),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder banner() => find.byKey(const Key('prescription-status-banner'));

    testWidgets('hospitals and schemes load at sign-in, before their tab is opened (App.tsx:337-342)', (tester) async {
      facilities.onFacilities = () => const FacilityDirectory(
        scope: DirectoryScope(state: 'Haryana', district: 'Faridabad'),
        facilities: [Facility(id: 'bk', name: 'BK Civil Hospital')],
      );
      await pumpSignedIn(tester);
      expect([facilities.facilityCalls, facilities.schemeCalls], [1, 1]);

      await tester.tap(find.byKey(const Key('tab-facilities')));
      await tester.pumpAndSettle();
      expect(find.text('BK Civil Hospital'), findsOneWidget);
      expect(facilities.facilityCalls, 1); // opening the tab does not load again
    });

    testWidgets('not in the PWA: the app asks for the location when it opens, once, and looks again when shown', (
      tester,
    ) async {
      location.onAllow = harphalaPhone; // the patient taps "Allow"
      directions.onLocate = (_) => harphala;
      await pumpSignedIn(tester);
      expect(location.asks.where((ask) => ask), hasLength(1));
      expect(directions.located, contains(harphalaPhone));
      expect(facilities.sentNear, contains(harphalaPhone)); // the hospital list nearest first

      await tester.tap(find.byKey(const Key('tab-facilities')));
      await tester.pumpAndSettle();
      expect(location.asks.where((ask) => ask), hasLength(1)); // the tab does not ask again
      expect(find.text('हरफला से दूरी (आपकी लोकेशन)'), findsOneWidget);

      // Back from the phone's settings, or after a while: where the phone is now, without asking.
      final looks = location.asks.length;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(location.asks.length, looks + 1);
      expect(location.asks.last, isFalse);
    });

    testWidgets('the hospitals tab starts fresh each time it is opened (App.tsx:1455)', (tester) async {
      await pumpSignedIn(tester);
      await tester.tap(find.byKey(const Key('tab-facilities')));
      await tester.pumpAndSettle();
      expect(find.text('अस्पताल व योजनाएँ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('directory-schemes')));
      await tester.enterText(find.byKey(const Key('directory-search')), 'civil');
      await tester.pumpAndSettle();
      expect(find.text('पात्रता के लिए आधिकारिक सत्यापन जरूरी है।'), findsOneWidget); // the schemes view

      await tester.tap(find.byKey(const Key('tab-vda')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('directory-search')), findsNothing);
      await tester.tap(find.byKey(const Key('tab-facilities')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('directory-search'))).controller!.text, isEmpty);
      expect(find.text('पात्रता के लिए आधिकारिक सत्यापन जरूरी है।'), findsNothing); // back on hospitals
    });

    testWidgets('Medicines: the reminder window opens over everything, and X closes it (App.tsx:1378-1391)', (
      tester,
    ) async {
      prescriptions.onCurrent = () => CurrentPrescriptionState(activePlan: verifiedPlan());
      await pumpSignedIn(tester);
      await tester.tap(find.byKey(const Key('tab-reminders')));
      await tester.pumpAndSettle();
      expect(find.text('स्वास्थ्यकर्मी द्वारा सत्यापित दवाइयाँ'), findsOneWidget);

      await tester.tap(find.byKey(const Key('medicines-configure')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('medicine-reminders-screen')), findsOneWidget);
      expect(find.text('इस पर्ची में डॉक्टर ने ये दवाइयाँ लिखी हैं:'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reminders-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('medicine-reminders-screen')), findsNothing);
      expect(chime.played, ['start'], reason: 'only the tab tap chimes');
    });

    testWidgets('Medicines: after a rejection, "upload another" opens the prescription photo screen, no chime', (
      tester,
    ) async {
      prescriptions.onCurrent = () => const CurrentPrescriptionState(
        latestSubmission: PrescriptionSubmission(
          id: 'rec-2',
          extractionStatus: 'EXTRACTED',
          verificationStatus: 'REJECTED',
        ),
      );
      await pumpSignedIn(tester);
      await tester.tap(find.byKey(const Key('tab-reminders')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('medicines-submit-again')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rx-home')), findsOneWidget);
      expect(find.byKey(const Key('rx-locked')), findsNothing, reason: 'approved: no lock message');
      expect(chime.played, ['start']);

      await tester.tap(find.byKey(const Key('rx-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rx-home')), findsNothing);
      expect(find.text('पर्ची स्वीकार नहीं हुई'), findsOneWidget, reason: 'back on the Medicines tab');
    });

    void setLifecycle(WidgetTester tester, List<AppLifecycleState> states) {
      for (final state in states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    testWidgets('checks once when the chat session is ready, then every 60 s', (tester) async {
      await pumpSignedIn(tester);
      expect(prescriptions.statusSessionIds, ['session-1']);

      await tester.pump(const Duration(seconds: 59));
      expect(prescriptions.statusChecks, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(prescriptions.statusChecks, 2);
      await tester.pump(const Duration(seconds: 60));
      expect(prescriptions.statusChecks, 3);
    });

    testWidgets('no 60 s checks in the background; one check when the app is shown again', (tester) async {
      await pumpSignedIn(tester);
      addTearDown(() => setLifecycle(tester, [AppLifecycleState.resumed]));
      setLifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);

      await tester.pump(const Duration(seconds: 120));
      expect(prescriptions.statusChecks, 1);

      setLifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pump();
      expect(prescriptions.statusChecks, 2);
    });

    testWidgets('reads the profile again each time the app is shown; a failure is ignored (App.tsx:750-762)', (
      tester,
    ) async {
      await pumpSignedIn(tester);
      expect(auth.profileRefreshes, 0); // not at sign-in: only after the app was in the background
      addTearDown(() => setLifecycle(tester, [AppLifecycleState.resumed]));

      setLifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      await tester.pump();
      expect(auth.profileRefreshes, 0);
      setLifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pump();
      expect(auth.profileRefreshes, 1);

      auth.refreshProfileError = VdaApiError('Profile validation failed with status 503', 503);
      setLifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      setLifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pumpAndSettle();
      expect(auth.profileRefreshes, 2);
      expect(find.text('सेहत साथी'), findsNWidgets(2)); // still signed in, nothing shown
    });

    testWidgets('a health-worker approval shows the green banner and the same chat message', (tester) async {
      prescriptions.onCurrent = () => statusReply('VERIFIED');
      await pumpSignedIn(tester);

      expect(banner(), findsOneWidget);
      expect(find.descendant(of: banner(), matching: find.text(approvedHi)), findsOneWidget);
      expect(find.descendant(of: banner(), matching: find.text('ठीक है')), findsOneWidget);
      final color = (tester.widget<Container>(banner()).color);
      expect(color, VdaColors.emerald900);
      expect(find.text(approvedHi), findsNWidgets(2)); // banner + chat message
    });

    testWidgets('"ठीक है" hides the banner; the chat message stays', (tester) async {
      prescriptions.onCurrent = () => statusReply('VERIFIED');
      await pumpSignedIn(tester);

      await tester.tap(find.byKey(const Key('prescription-status-dismiss')));
      await tester.pumpAndSettle();
      expect(banner(), findsNothing);
      expect(statusStore.notices, isEmpty);
      expect(find.text(approvedHi), findsOneWidget); // the chat message

      await tester.pump(const Duration(seconds: 60)); // the next check does not bring it back
      expect(banner(), findsNothing);
    });

    testWidgets('English app: English notice and "Dismiss"', (tester) async {
      prescriptions.onCurrent = () => statusReply('REJECTED');
      await pumpSignedIn(tester, lang: 'en');
      expect(
        find.descendant(
          of: banner(),
          matching: find.text('Your prescription was not approved. Check the Medicines tab.'),
        ),
        findsOneWidget,
      );
      expect(find.descendant(of: banner(), matching: find.text('Dismiss')), findsOneWidget);
    });

    testWidgets('no banner while the prescription is still pending', (tester) async {
      prescriptions.onCurrent = () => statusReply('PENDING_VERIFICATION');
      await pumpSignedIn(tester);
      expect(banner(), findsNothing);
    });

    testWidgets('a failed check shows nothing and the next one still runs', (tester) async {
      var calls = 0;
      prescriptions.onCurrent = () {
        calls++;
        if (calls == 1) throw Exception('offline');
        return statusReply('VERIFIED');
      };
      await pumpSignedIn(tester);
      expect(banner(), findsNothing);
      await tester.pump(const Duration(seconds: 60));
      expect(banner(), findsOneWidget);
    });
  });

  group('prescription first: medicines and chat open after the CHO approves (23 Dec 2026)', () {
    late FakeRxApi rxApi;
    late MemoryRxApprovalStore approvals;
    late FakePrescriptionCamera camera;

    setUp(() {
      rxApi = FakeRxApi(approved: false);
      approvals = MemoryRxApprovalStore();
      camera = FakePrescriptionCamera();
    });

    Future<void> pumpPatient(WidgetTester tester, {String lang = 'hi'}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chimePlayerProvider.overrideWithValue(chime),
            authServiceProvider.overrideWithValue(auth),
            authControllerProvider.overrideWith(() => SignedInAuthController(user)),
            chatApiProvider.overrideWithValue(FakeChatApi()),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            prescriptionApiProvider.overrideWithValue(FakePrescriptionApi()),
            prescriptionStatusStoreProvider.overrideWithValue(MemoryPrescriptionStatusStore()),
            reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
            facilitiesApiProvider.overrideWithValue(facilities),
            deviceLocationProvider.overrideWithValue(location),
            directionsApiProvider.overrideWithValue(directions),
            voiceRecorderProvider.overrideWithValue(recorder),
            languageProvider.overrideWith(() => _FixedLanguage(lang)),
            rxApiProvider.overrideWithValue(rxApi),
            rxApprovalStoreProvider.overrideWithValue(approvals),
            prescriptionCameraProvider.overrideWithValue(camera),
            prescriptionPhotoFileProvider.overrideWithValue(instantPhotoFile),
          ],
          child: MaterialApp(home: AppShell(user: user)),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder key(String value) => find.byKey(Key(value));

    testWidgets('before approval: the photo screen comes first, with the lock message; no chat', (tester) async {
      await pumpPatient(tester);
      expect(key('rx-home'), findsOneWidget);
      expect(key('rx-locked'), findsOneWidget);
      expect(find.text('पहले अपना पर्चा भेजें'), findsOneWidget);
      expect(key('rx-take-photo'), findsOneWidget);
      expect(key('chat-mic'), findsNothing);
      expect(rxApi.statusCalls, 1);
    });

    testWidgets('before approval: Medicines is locked and leads to the photo screen', (tester) async {
      await pumpPatient(tester);
      await tester.tap(key('tab-reminders'));
      await tester.pumpAndSettle();
      expect(key('rx-medicines-locked'), findsOneWidget);
      expect(find.text('मेरी दवाइयां व रिमाइंडर'), findsNothing);

      await tester.tap(key('rx-go-to-prescription'));
      await tester.pumpAndSettle();
      expect(key('rx-home'), findsOneWidget);
    });

    testWidgets('before approval: hospitals and schemes, the profile and 108 stay open', (tester) async {
      await pumpPatient(tester);
      await tester.tap(key('rx-emergency'));
      await tester.pumpAndSettle();
      expect(key('dial-108'), findsOneWidget);
      await tester.tap(key('sos-done'));
      await tester.pumpAndSettle();

      await tester.tap(key('tab-facilities'));
      await tester.pumpAndSettle();
      expect(key('rx-home'), findsNothing);
      expect(facilities.facilityCalls, greaterThan(0));

      await tester.tap(key('tab-profile'));
      await tester.pumpAndSettle();
      expect(find.text('मेरी प्रोफ़ाइल'), findsOneWidget);
    });

    testWidgets('English lock message', (tester) async {
      await pumpPatient(tester, lang: 'en');
      expect(find.text('First, send your prescription'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
    });

    testWidgets('the CHO approves: the next check (every minute) opens the chat and remembers it', (tester) async {
      await pumpPatient(tester);
      expect(key('chat-mic'), findsNothing);

      rxApi.onStatus = () => const RxStatus(approved: true, photos: []);
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(key('chat-mic'), findsOneWidget);
      expect(key('rx-home'), findsNothing);
      expect(approvals.approved, {user.id});

      final calls = rxApi.statusCalls;
      await tester.pump(const Duration(seconds: 120));
      expect(rxApi.statusCalls, calls, reason: 'no minute checks once approved');
    });

    testWidgets('an approval remembered on the phone opens the app even when offline', (tester) async {
      approvals.approved.add(user.id);
      rxApi.onStatus = () => throw const RxApiException(RxFailure.network);
      await pumpPatient(tester);
      expect(key('chat-mic'), findsOneWidget);
      await tester.tap(key('tab-reminders'));
      await tester.pumpAndSettle();
      expect(find.text('मेरी दवाइयां व रिमाइंडर'), findsOneWidget);
    });

    testWidgets('a photo lost when Android closed the app comes back on the photo screen (locked)', (tester) async {
      camera.lost = cameraJpeg();
      await pumpPatient(tester);
      expect(key('rx-locked'), findsOneWidget);
      expect(key('rx-preview'), findsOneWidget);
    });

    testWidgets('a photo lost when Android closed the app opens the photo screen over the chat (approved)', (
      tester,
    ) async {
      approvals.approved.add(user.id);
      rxApi.onStatus = () => const RxStatus(approved: true, photos: []);
      camera.lost = cameraJpeg();
      await pumpPatient(tester);
      expect(key('rx-back'), findsOneWidget, reason: 'opened over the app');
      expect(key('rx-preview'), findsOneWidget);
      expect(key('rx-locked'), findsNothing);
    });

    testWidgets('only the server can lock an approved patient again', (tester) async {
      approvals.approved.add(user.id);
      rxApi.onStatus = () => const RxStatus(approved: null, photos: []);
      await pumpPatient(tester);
      expect(key('chat-mic'), findsOneWidget, reason: 'no answer about approval keeps it open');

      rxApi.onStatus = () => const RxStatus(approved: false, photos: []);
      await ProviderScope.containerOf(tester.element(find.byType(AppShell)))
          .read(rxStatusControllerProvider.notifier)
          .refresh();
      await tester.pumpAndSettle();
      expect(key('rx-locked'), findsOneWidget);
      expect(approvals.approved, isEmpty);
    });
  });
}
