import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/chat/presentation/chat_screen.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

import '../../../helpers/test_fakes.dart';
import '../../directions/directions_samples.dart';

void main() {
  late FakeChatApi api;
  late FakePrescriptionApi prescriptions;
  late FakePrescriptionFilePicker picker;
  late FakePrescriptionCamera camera;
  late FakeDirectionsApi directions;
  late FakeDeviceLocation location;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpChat(WidgetTester tester, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          authServiceProvider.overrideWithValue(FakeAuthService()),
          chatApiProvider.overrideWithValue(api),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          chimePlayerProvider.overrideWithValue(RecordingChimePlayer()),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          prescriptionApiProvider.overrideWithValue(prescriptions),
          reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
          prescriptionFilePickerProvider.overrideWithValue(picker),
          prescriptionCameraProvider.overrideWithValue(camera),
          prescriptionPhotoFileProvider.overrideWithValue(instantPhotoFile),
          directionsApiProvider.overrideWithValue(directions),
          deviceLocationProvider.overrideWithValue(location),
        ],
        child: MaterialApp(
          home: Scaffold(body: ChatScreen(user: user)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    api = FakeChatApi();
    prescriptions = FakePrescriptionApi();
    picker = FakePrescriptionFilePicker();
    camera = FakePrescriptionCamera();
    directions = FakeDirectionsApi();
    location = FakeDeviceLocation(harphalaPhone);
    directions.onLocate = (_) => harphala;
    directions.onDirections = (need, _) => harphalaAnswer(emergency: need.name == 'emergency');
  });

  testWidgets('shows the patient name, the Hindi greeting and the three suggestion chips', (tester) async {
    await pumpChat(tester);
    expect(find.text('Test Patient'), findsOneWidget);
    expect(find.textContaining('नमस्ते Test Patient जी'), findsOneWidget);
    expect(find.text('मेरी दवाइयों का समय'), findsOneWidget);
    expect(find.text('नजदीकी सरकारी अस्पताल'), findsOneWidget);
    expect(find.text('आयुष्मान भारत योजना लाभ'), findsOneWidget);
  });

  testWidgets('tapping a chip sends it as a question and shows the answer with its source label', (tester) async {
    api.onTurn = (turn) => answerFor('Answer: ${turn.text}', provenance: 'KNOWLEDGE');
    await pumpChat(tester);
    // The chip row scrolls sideways; bring the chip into view first, as a patient would.
    await tester.ensureVisible(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.pumpAndSettle();
    expect(api.turns.single.text, 'नजदीकी सरकारी अस्पताल');
    expect(find.text('Answer: नजदीकी सरकारी अस्पताल'), findsOneWidget);
    expect(find.text('अधिकृत जानकारी से'), findsOneWidget);
  });

  testWidgets('typing shows the send button, and sending clears the box', (tester) async {
    await pumpChat(tester, lang: 'en');
    expect(find.byKey(const Key('chat-send')), findsNothing);
    await tester.enterText(find.byKey(const Key('chat-input')), 'Salt for BP?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('Answer: Salt for BP?'), findsOneWidget);
    expect(find.byKey(const Key('chat-send')), findsNothing);
  });

  testWidgets('SOS opens the dial with 108, 104, 112 and 14555, and Done closes it', (tester) async {
    await pumpChat(tester);
    await tester.tap(find.byKey(const Key('sos-button')));
    await tester.pumpAndSettle();
    expect(find.text('आपातकालीन त्वरित डायल (24x7)'), findsOneWidget);
    for (final number in ['108', '104', '112', '14555']) {
      expect(find.byKey(Key('dial-$number')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('sos-done')));
    await tester.pumpAndSettle();
    expect(find.text('आपातकालीन त्वरित डायल (24x7)'), findsNothing);
  });

  testWidgets('an emergency answer shows the red card under the question, and Back hides it', (tester) async {
    api.onTurn = (_) => answerFor(
      'Go to hospital now',
      escalation: true,
      facilities: const [ClinicalReviewFacility(name: 'CHC Ballabgarh', district: 'Faridabad')],
    );
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'chest pain');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    expect(find.text('जरूरी सूचना'), findsOneWidget);
    expect(find.text('एम्बुलेंस बुलाएं'), findsOneWidget);
    expect(find.text('CHC Ballabgarh'), findsOneWidget);

    await tester.ensureVisible(find.text('वापस जाएं')); // the chat followed the card down to its nearest hospital
    await tester.pumpAndSettle();
    await tester.tap(find.text('वापस जाएं'));
    await tester.pumpAndSettle();
    expect(find.text('जरूरी सूचना'), findsNothing);
  });

  testWidgets('an emergency card names the nearest government hospital with its distance (not in the PWA)', (
    tester,
  ) async {
    api.onTurn = (_) => answerFor('Go to hospital now', escalation: true);
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'chest pain');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    final nearest = find.byKey(const Key('nearest-emergency'));
    expect(find.descendant(of: nearest, matching: find.text('बल्लभगढ़ उप-मंडल (सरकारी) अस्पताल')), findsOneWidget);
    expect(find.descendant(of: nearest, matching: find.textContaining('12 किमी')), findsOneWidget);
    expect(find.descendant(of: nearest, matching: find.text('कॉल करें')), findsOneWidget);
    // The ambulance button stays above it.
    expect(tester.getTopLeft(find.text('एम्बुलेंस बुलाएं')).dy, lessThan(tester.getTopLeft(nearest).dy));
    expect(directions.asked.single.need.name, 'emergency');
    // No "no hospital found" line under the nearest hospital, even though the backend sent no list.
    expect(find.textContaining('कोई उपयुक्त अस्पताल नहीं मिला'), findsNothing);
  });

  testWidgets('when the way under the newest answer arrives later, the chat scrolls down to show all of it', (
    tester,
  ) async {
    final later = Completer<DirectionsAnswer>();
    directions.onDirections = (need, _) => later.future;
    // Only the newest reply sends the patient to a hospital.
    api.onTurn = (turn) => turn.text == 'what should I do'
        ? answerFor('Please go to the nearest hospital for a check-up.')
        : answerFor('Answer: ${turn.text}');
    await pumpChat(tester);
    for (final question in ['one', 'two', 'three', 'what should I do']) {
      await tester.enterText(find.byKey(const Key('chat-input')), question);
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat-send')));
      // Not "settle": the card's spinner turns until its answer comes, or for NearestCentreCard.wait.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(list.pixels, list.maxScrollExtent);
    final before = list.maxScrollExtent;

    later.complete(harphalaAnswer());
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(list.maxScrollExtent, greaterThan(before)); // the card grew
    expect(list.pixels, list.maxScrollExtent); // and the chat followed it
  });

  testWidgets('a reply that sends the patient to the nearest hospital shows the way under it (not in the PWA)', (
    tester,
  ) async {
    api.onTurn = (_) => answerFor('Please go to the nearest hospital for a check-up.');
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'my BP is high');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    final card = find.byKey(const Key('nearest-hospital'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('सबसे पास का सरकारी अस्पताल')), findsOneWidget);
    expect(directions.asked.single.need.name, 'hospital');
  });

  testWidgets('the "nearest government hospital" chip gets the way under its answer (not in the PWA)', (tester) async {
    api.onTurn = (_) => answerFor('Here are hospitals in Faridabad.');
    await pumpChat(tester);
    await tester.ensureVisible(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-hospital')), findsOneWidget);
  });

  testWidgets('a reply that lists hospitals over our card says one short line instead (21 Dec review)', (tester) async {
    // The backend's own list did not match our card (other names, no distances), and was a wall of text.
    api.onTurn = (_) => answerFor(
      'Near your area:\n1. BK Civil Hospital\nPhone: 0129 2412345\n2. CHC Kheri Kalan\nPhone: 0129 2234567',
    );
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'nearest government hospital');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-hospital')), findsOneWidget);
    expect(find.text('आपके पास के सरकारी केंद्र नीचे दिए हैं।'), findsOneWidget);
    expect(find.textContaining('CHC Kheri Kalan'), findsNothing);
  });

  testWidgets('a question about a centre by its name gets that centre, with "Call" and "Show way" (21 Dec)', (
    tester,
  ) async {
    directions.onNearby = (_) => NearbyCentres.fromJson({
      'facilities': [
        centreJson(id: 'FBD-072', pmjayId: null, name: 'PHC Seekri', level: 'PHC', minutes: 10),
        centreJson(
          id: 'FBD-084',
          name: 'BK Civil Hospital',
          nameHi: 'बी.के. सिविल अस्पताल',
          level: 'DH',
          distanceHi: '18 किमी',
        ),
      ],
    });
    api.onTurn = (_) => answerFor('Hospitals:\n1. BK Civil Hospital\nPhone: 0129 1\n2. ESIC Hospital\nPhone: 0129 2');
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'BK Civil kaise jaun?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('nearest-hero-FBD-084'));
    expect(find.descendant(of: card, matching: find.text('आपका पूछा हुआ केंद्र')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('बी.के. सिविल अस्पताल')), findsOneWidget);
    expect(find.byKey(const Key('hero-way-FBD-084')), findsOneWidget);
    expect(find.byKey(const Key('nearest-hero-FBD-072')), findsNothing);
    // The backend's own list is not shown: one line about the card instead.
    expect(find.text('आपने जिस केंद्र के बारे में पूछा, वह नीचे है।'), findsOneWidget);
    expect(find.textContaining('ESIC'), findsNothing);
  });

  testWidgets('a reply with no card keeps its whole text, phone numbers and all', (tester) async {
    api.onTurn = (_) => answerFor('Helplines:\nPhone: 104\nPhone: 14555');
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'helpline number');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phone: 14555'), findsOneWidget);
  });

  testWidgets('an ordinary answer gets no directions card', (tester) async {
    api.onTurn = (_) => answerFor('Take your medicine after food.');
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'when do I take it');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nearest-hospital')), findsNothing);
    expect(find.byKey(const Key('nearest-routine')), findsNothing);
    expect(directions.asked, isEmpty);
  });

  testWidgets('choosing a PDF and sending it shows the file in the bubble and the result message', (tester) async {
    picker.next = pickedFile('rx.pdf', 'application/pdf');
    await pumpChat(tester);
    await tester.tap(find.text('पर्ची अपलोड करें'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    expect(prescriptions.uploads.single.file.name, 'rx.pdf');
    expect(find.text('rx.pdf'), findsOneWidget); // in the patient's bubble
    expect(find.text('PDF'), findsOneWidget); // the type badge
    expect(find.text('[Prescription Attachment: rx.pdf]'), findsOneWidget);
    expect(find.text('मैं आपकी पर्ची देख रही हूँ…'), findsOneWidget);
    expect(find.textContaining('पर्ची की जानकारी की जाँच बाकी है।'), findsOneWidget);
  });

  group('prescription photo (VdaTab.tsx:511-555, 924-936)', () {
    const photoName = 'prescription-1700000000000.jpg';

    Future<void> takePhoto(WidgetTester tester, {String label = 'फोटो खींचें'}) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('the photo is shown for review and nothing is sent until "पुष्टि करें और अपलोड करें"', (tester) async {
      camera.next = cameraJpeg();
      await pumpChat(tester);
      await takePhoto(tester);

      expect(find.byKey(const Key('photo-review')), findsOneWidget);
      expect(find.text('पर्ची की फोटो देखें'), findsOneWidget);
      expect(find.text('लिखावट साफ़ और पूरी दिख रही है? पुष्टि करने पर ही फोटो भेजी जाएगी।'), findsOneWidget);
      expect(find.bySemanticsLabel('खींची हुई पर्ची'), findsOneWidget);
      expect(find.text('फिर फोटो लें'), findsOneWidget);
      expect(find.text('रद्द करें'), findsOneWidget);
      expect(prescriptions.uploads, isEmpty);

      await tester.tap(find.text('पुष्टि करें और अपलोड करें'));
      await tester.pumpAndSettle();

      expect(prescriptions.uploads.single.file.name, photoName);
      expect(prescriptions.uploads.single.file.mimeType, 'image/jpeg');
      expect(find.byKey(const Key('photo-review')), findsNothing);
      expect(find.text('[Prescription Attachment: $photoName]'), findsOneWidget);
      expect(find.text('मैं आपकी पर्ची देख रही हूँ…'), findsOneWidget);
    });

    testWidgets('"रद्द करें" closes the review without sending', (tester) async {
      camera.next = cameraJpeg();
      await pumpChat(tester);
      await takePhoto(tester);
      await tester.tap(find.byKey(const Key('photo-cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('photo-review')), findsNothing);
      expect(prescriptions.uploads, isEmpty);
    });

    testWidgets('"फिर फोटो लें" opens the camera again', (tester) async {
      camera.next = cameraJpeg();
      await pumpChat(tester);
      await takePhoto(tester);
      await tester.tap(find.byKey(const Key('photo-retake')));
      await tester.pumpAndSettle();

      expect(camera.takeCalls, 2);
      expect(find.byKey(const Key('photo-review')), findsOneWidget);
    });

    testWidgets('the review is in English for English patients', (tester) async {
      camera.next = cameraJpeg();
      await pumpChat(tester, lang: 'en');
      await takePhoto(tester, label: 'Take Photo');

      expect(find.text('Review prescription photo'), findsOneWidget);
      expect(find.text('Retake'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Confirm & Upload'), findsOneWidget);
    });

    testWidgets('closing the camera without a photo leaves the chat as it was', (tester) async {
      camera.next = null;
      await pumpChat(tester);
      await takePhoto(tester);

      expect(camera.takeCalls, 1);
      expect(find.byKey(const Key('photo-review')), findsNothing);
      expect(find.byKey(const Key('close-attachment-error')), findsNothing);
    });

    testWidgets('no camera access shows the red line under the input deck', (tester) async {
      camera.next = const PrescriptionCameraException(CameraFailureKind.unavailable);
      await pumpChat(tester);
      await takePhoto(tester);

      expect(find.text('कैमरा उपलब्ध नहीं है। फोन की कैमरा अनुमति जाँचें।'), findsOneWidget);
      expect(find.byKey(const Key('photo-review')), findsNothing);
    });

    testWidgets('a photo lost when Android closed the app comes back for review when the chat opens', (tester) async {
      camera.lost = cameraJpeg();
      await pumpChat(tester);
      expect(find.byKey(const Key('photo-review')), findsOneWidget);
    });
  });
}
