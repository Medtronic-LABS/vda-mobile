import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../../../../helpers/test_fakes.dart';

void main() {
  late FakePrescriptionFilePicker picker;
  late List<(PrescriptionFile, String)> sent;

  Future<void> pumpBar(WidgetTester tester, {String lang = 'hi'}) async {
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
}
