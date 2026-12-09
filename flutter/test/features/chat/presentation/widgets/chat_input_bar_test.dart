import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../../../../helpers/test_fakes.dart';

void main() {
  late FakePrescriptionFilePicker picker;
  late List<(PrescriptionFile, String)> sent;
  late int photoTaps;
  late int cameraErrorClears;

  Future<void> pumpBar(
    WidgetTester tester, {
    String lang = 'hi',
    bool cameraOpening = false,
    String? cameraError,
    PrescriptionFile? reviewPhoto,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVdaTheme(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatInputBar(
              lang: lang,
              enabled: true,
              onSend: (_) {},
              onTakePhoto: () => photoTaps++,
              cameraOpening: cameraOpening,
              cameraError: cameraError,
              onCloseCameraError: () => cameraErrorClears++,
              reviewPhoto: reviewPhoto,
              onPickPrescription: picker.pick,
              onSendPrescription: (file, text) => sent.add((file, text)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tapUpload(WidgetTester tester) async {
    await tester.tap(find.text('पर्ची अपलोड करें'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    picker = FakePrescriptionFilePicker();
    sent = [];
    photoTaps = 0;
    cameraErrorClears = 0;
  });

  testWidgets('a valid file shows the strip with its size line, and send uses the attachment text', (tester) async {
    picker.next = pickedFile('rx.pdf', 'application/pdf', size: 126362);
    await pumpBar(tester);
    await tapUpload(tester);

    expect(find.byKey(const Key('selected-file')), findsOneWidget);
    expect(find.text('rx.pdf'), findsOneWidget);
    expect(find.text('123.4 KB • PDF'), findsOneWidget);
    expect(find.text('Ask about rx.pdf...'), findsOneWidget); // English only, as in the PWA

    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(sent.single.$1.name, 'rx.pdf');
    expect(sent.single.$2, '[Prescription Attachment: rx.pdf]');
    expect(find.byKey(const Key('selected-file')), findsNothing); // cleared at once
  });

  testWidgets('typed text is sent with the file instead of the attachment text', (tester) async {
    picker.next = pickedFile('rx.jpg', 'image/jpeg');
    await pumpBar(tester);
    await tapUpload(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'Is this right?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(sent.single.$2, 'Is this right?');
  });

  testWidgets('the paperclip opens the same chooser, and the X removes the file', (tester) async {
    picker.next = pickedFile('rx.png', 'image/png');
    await pumpBar(tester);
    await tester.tap(find.byKey(const Key('chat-attach')));
    await tester.pumpAndSettle();
    expect(find.text('rx.png'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-file')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selected-file')), findsNothing);
    expect(find.byKey(const Key('chat-send')), findsNothing);
  });

  testWidgets('another type is refused with the PWA text, in Hindi and English', (tester) async {
    picker.next = pickedFile('rx.heic', 'image/heic');
    await pumpBar(tester);
    await tapUpload(tester);
    expect(find.text('केवल PDF, JPG या PNG पर्ची अपलोड कर सकते हैं।'), findsOneWidget);
    expect(find.byKey(const Key('selected-file')), findsNothing);

    await tester.tap(find.byKey(const Key('close-attachment-error')));
    await tester.pumpAndSettle();
    expect(find.textContaining('केवल PDF'), findsNothing);
  });

  testWidgets('a file over 10 MB is refused; exactly 10 MB is allowed', (tester) async {
    picker.next = pickedFile('big.pdf', 'application/pdf', size: 10 * 1024 * 1024 + 1);
    await pumpBar(tester, lang: 'en');
    await tester.tap(find.text('Upload Prescription'));
    await tester.pumpAndSettle();
    expect(find.text('File size must be under 10MB.'), findsOneWidget);

    picker.next = pickedFile('ok.pdf', 'application/pdf', size: 10 * 1024 * 1024);
    await tester.tap(find.text('Upload Prescription'));
    await tester.pumpAndSettle();
    expect(find.text('File size must be under 10MB.'), findsNothing); // a new pick clears the error first
    expect(find.text('ok.pdf'), findsOneWidget);
  });

  testWidgets('cancelling the chooser changes nothing', (tester) async {
    await pumpBar(tester);
    await tapUpload(tester);
    expect(find.byKey(const Key('selected-file')), findsNothing);
    expect(sent, isEmpty);
  });

  group('camera (VdaTab.tsx:511-530, 941-943)', () {
    testWidgets('"फोटो खींचें" opens the camera', (tester) async {
      await pumpBar(tester);
      await tester.tap(find.text('फोटो खींचें'));
      await tester.pump();
      expect(photoTaps, 1);
    });

    testWidgets('while the camera opens, the button says so and cannot be tapped again', (tester) async {
      await pumpBar(tester, cameraOpening: true);
      expect(find.text('कैमरा खुल रहा है…'), findsOneWidget);
      await tester.tap(find.byKey(const Key('take-photo')));
      await tester.pump();
      expect(photoTaps, 0);

      await pumpBar(tester, lang: 'en', cameraOpening: true);
      expect(find.text('Opening camera…'), findsOneWidget);
    });

    testWidgets('a camera problem shows in the red strip, and its X clears it', (tester) async {
      await pumpBar(tester, cameraError: 'फोटो नहीं ली जा सकी। फिर कोशिश करें।');
      expect(find.text('फोटो नहीं ली जा सकी। फिर कोशिश करें।'), findsOneWidget);
      await tester.tap(find.byKey(const Key('close-attachment-error')));
      await tester.pump();
      expect(cameraErrorClears, 1);
    });

    testWidgets('choosing a file clears a camera problem, as the PWA has one error line', (tester) async {
      await pumpBar(tester, cameraError: 'फोटो नहीं ली जा सकी। फिर कोशिश करें।');
      await tapUpload(tester);
      expect(cameraErrorClears, 1);
    });

    testWidgets('taking a photo clears a file problem', (tester) async {
      picker.next = pickedFile('rx.heic', 'image/heic');
      await pumpBar(tester);
      await tapUpload(tester);
      expect(find.textContaining('केवल PDF'), findsOneWidget);

      await tester.tap(find.text('फोटो खींचें'));
      await tester.pump();
      expect(find.textContaining('केवल PDF'), findsNothing);
      expect(photoTaps, 1);
    });

    testWidgets('a photo going to review clears a chosen file (VdaTab.tsx:505-508)', (tester) async {
      picker.next = pickedFile('rx.pdf', 'application/pdf');
      await pumpBar(tester);
      await tapUpload(tester);
      expect(find.byKey(const Key('selected-file')), findsOneWidget);

      await pumpBar(
        tester,
        reviewPhoto: PrescriptionFile(bytes: tinyPng, name: 'prescription-1.jpg', mimeType: 'image/jpeg'),
      );
      await tester.pump();
      expect(find.byKey(const Key('selected-file')), findsNothing);
    });
  });
}
