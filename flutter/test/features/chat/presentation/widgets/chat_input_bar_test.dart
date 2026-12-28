import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_input_bar.dart';

void main() {
  late List<String> sent;
  late int photoTaps;
  late int micTaps;
  late int typedSends;

  Future<void> pumpBar(WidgetTester tester, {String lang = 'hi', bool enabled = true, int inputClears = 0}) async {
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
              enabled: enabled,
              onSend: sent.add,
              onTakePhoto: () => photoTaps++,
              onMicTap: () => micTaps++,
              inputClears: inputClears,
              onTypedSend: () => typedSends++,
            ),
          ),
        ),
      ),
    );
  }

  setUp(() {
    sent = [];
    photoTaps = 0;
    micTaps = 0;
    typedSends = 0;
  });

  testWidgets('"फोटो खींचें" opens the prescription photo screen; there is no upload button or paperclip', (
    tester,
  ) async {
    await pumpBar(tester);
    await tester.tap(find.byKey(const Key('take-photo')));
    expect(photoTaps, 1);
    expect(find.text('फोटो खींचें'), findsOneWidget);
    expect(find.text('पर्ची अपलोड करें'), findsNothing);
    expect(find.byIcon(LucideIcons.paperclip), findsNothing);
  });

  testWidgets('the send button appears with text, sends it trimmed and empties the box', (tester) async {
    await pumpBar(tester);
    expect(find.byKey(const Key('chat-send')), findsNothing);
    await tester.enterText(find.byKey(const Key('chat-input')), '  बुखार है  ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pump();
    expect(sent, ['बुखार है']);
    expect(typedSends, 1);
    expect(find.byKey(const Key('chat-send')), findsNothing);
  });

  testWidgets('spaces alone are not sent', (tester) async {
    await pumpBar(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(sent, isEmpty);
    expect(typedSends, 0);
  });

  testWidgets('a suggestion chip sends its label, without clearing the voice rows', (tester) async {
    await pumpBar(tester, lang: 'en');
    await tester.tap(find.text('My medication schedule'));
    expect(sent, ['My medication schedule']);
    expect(typedSends, 0);
  });

  testWidgets('while an answer is coming, nothing can be sent and the photo button does nothing', (tester) async {
    await pumpBar(tester, enabled: false);
    await tester.tap(find.byKey(const Key('take-photo')));
    await tester.tap(find.text('मेरी दवाइयों का समय'));
    expect(photoTaps, 0);
    expect(sent, isEmpty);
  });

  testWidgets('a sent voice question empties the text box', (tester) async {
    await pumpBar(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'half typed');
    await pumpBar(tester, inputClears: 1);
    expect(find.text('half typed'), findsNothing);
  });

  testWidgets('the microphone calls its handler', (tester) async {
    await pumpBar(tester);
    await tester.tap(find.byIcon(LucideIcons.mic));
    expect(micTaps, 1);
  });
}
