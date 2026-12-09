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
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeChatApi api;
  late FakePrescriptionApi prescriptions;
  late FakePrescriptionFilePicker picker;
  late FakePrescriptionCamera camera;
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

    await tester.tap(find.text('वापस जाएं'));
    await tester.pumpAndSettle();
    expect(find.text('जरूरी सूचना'), findsNothing);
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
