import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/presentation/chat_screen.dart';

import '../../../reminders/presentation/reminders_harness.dart';

/// The chat tab, shown or hidden like the shell does when another tab opens.
class _ChatTab extends StatelessWidget {
  const _ChatTab({required this.user, required this.visible, required this.onManage});

  final UserProfile user;
  final ValueNotifier<bool> visible;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: visible,
    builder: (_, shown, _) => ChatScreen(user: user, visible: shown, onOpenMedicineReminders: onManage),
  );
}

void main() {
  late RemindersHarness app;
  late ValueNotifier<bool> visible;
  late int manageTaps;

  setUp(() {
    app = RemindersHarness();
    visible = ValueNotifier(true);
    manageTaps = 0;
  });

  Future<void> pumpChat(WidgetTester tester, {String lang = 'hi'}) => app.pump(
    tester,
    _ChatTab(user: app.user, visible: visible, onManage: () => manageTaps++),
    lang: lang,
  );

  Finder button(String medicine, String time, String action) =>
      find.byKey(Key('todays-medicines-${app.reminderId(medicine)}:$time-$action'));

  bool enabled(WidgetTester tester, Finder button) =>
      tester.widget<Opacity>(find.descendant(of: button, matching: find.byType(Opacity))).opacity == 1;

  Finder feedback() => find.byKey(const Key('todays-medicines-feedback'));

  testWidgets('no card while there are no reminders on the phone', (tester) async {
    await pumpChat(tester);
    expect(find.text('आज की दवाइयाँ'), findsNothing);
  });

  testWidgets('lists today\'s doses with the PWA Hindi texts', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    expect(find.text('आज की दवाइयाँ'), findsOneWidget);
    expect(find.text('दवा रिमाइंडर'), findsOneWidget);
    expect(find.text('आज 0/3 दवा लेने की पुष्टि हुई'), findsOneWidget);
    expect(find.text('○ Amlodipine'), findsOneWidget);
    expect(find.text('○ Metformin'), findsNWidgets(2));
    expect(find.text('08:00'), findsNWidgets(2));
    expect(find.text('21:00'), findsOneWidget);
    expect(find.text('ले ली'), findsNWidgets(3));
    expect(find.text('नहीं ली'), findsNWidgets(3));
    expect(find.text('बाद में'), findsNWidgets(3));
    expect(find.text('छोड़ दी'), findsNothing); // the PWA has words for Skip but no button
    expect(feedback(), findsNothing);
  });

  testWidgets('English texts match the PWA', (tester) async {
    await pumpChat(tester, lang: 'en');
    await app.withReminders(tester);
    expect(find.text('Today’s medicines'), findsOneWidget);
    expect(find.text('Manage'), findsOneWidget);
    expect(find.text('0/3 doses marked taken today'), findsOneWidget);
    expect(find.text('Taken'), findsNWidgets(3));
    expect(find.text('Not taken'), findsNWidgets(3));
    expect(find.text('Later'), findsNWidgets(3));
    await tester.tap(button('Amlodipine', '08:00', 'TAKEN'));
    await tester.pumpAndSettle();
    expect(find.text('Taken was saved on this device.'), findsOneWidget);
    await tester.tap(button('Metformin', '21:00', 'LATER'));
    await tester.pumpAndSettle();
    expect(find.text('Okay, we will remind you once more in 15 minutes.'), findsOneWidget);
  });

  testWidgets('Taken saves the dose: tick, count, saved line, and the button cannot be tapped again', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    final taken = button('Amlodipine', '08:00', 'TAKEN');
    expect(enabled(tester, taken), isTrue);
    await tester.tap(taken);
    await tester.pumpAndSettle();
    final key = '${app.reminderId('Amlodipine')}:08:00';
    expect(app.state.snapshot.todayOutcomeByKey[key], 'TAKEN');
    expect(find.text('✓ Amlodipine'), findsOneWidget);
    expect(find.text('आज 1/3 दवा लेने की पुष्टि हुई'), findsOneWidget);
    expect(find.text('दवा लेने की जानकारी इस फोन में सेव हो गई है।'), findsOneWidget);
    expect(enabled(tester, taken), isFalse);
    expect(enabled(tester, button('Amlodipine', '08:00', 'NOT_TAKEN')), isTrue);
    expect(enabled(tester, button('Metformin', '08:00', 'TAKEN')), isTrue);
  });

  testWidgets('Not taken replaces Taken and says so', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await tester.tap(button('Amlodipine', '08:00', 'TAKEN'));
    await tester.pumpAndSettle();
    await tester.tap(button('Amlodipine', '08:00', 'NOT_TAKEN'));
    await tester.pumpAndSettle();
    expect(app.state.snapshot.todayOutcomeByKey['${app.reminderId('Amlodipine')}:08:00'], 'NOT_TAKEN');
    expect(find.text('○ Amlodipine'), findsOneWidget);
    expect(find.text('आज 0/3 दवा लेने की पुष्टि हुई'), findsOneWidget);
    expect(find.text('दवा नहीं लेने की जानकारी इस फोन में सेव हो गई है।'), findsOneWidget);
    expect(enabled(tester, button('Amlodipine', '08:00', 'NOT_TAKEN')), isFalse);
    expect(enabled(tester, button('Amlodipine', '08:00', 'TAKEN')), isTrue);
  });

  testWidgets('Later sets one reminder in 15 minutes; KNOWN ISSUE #60: a second Later promises one again but sets '
      'nothing', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await app.controller.enableNotifications();
    await tester.pumpAndSettle();
    final before = app.alarms.scheduled.length;
    await tester.tap(button('Metformin', '08:00', 'LATER'));
    await tester.pumpAndSettle();
    expect(find.text('ठीक है, 15 मिनट बाद एक बार फिर याद दिलाया जाएगा।'), findsOneWidget);
    expect(app.alarms.scheduled.length, before + 1);
    await tester.tap(button('Metformin', '21:00', 'LATER')); // same medicine, same day: the limit is reached
    await tester.pumpAndSettle();
    expect(find.text('ठीक है, 15 मिनट बाद एक बार फिर याद दिलाया जाएगा।'), findsOneWidget);
    expect(app.alarms.scheduled.length, before + 1);
  });

  testWidgets('KNOWN ISSUE #60: a switched-off reminder is still listed, and Taken on it does nothing', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await app.controller.updateReminder(app.reminderId('Amlodipine'), times: const ['08:00'], active: false);
    await tester.pumpAndSettle();
    expect(find.text('○ Amlodipine'), findsOneWidget);
    await tester.tap(button('Amlodipine', '08:00', 'TAKEN'));
    await tester.pumpAndSettle();
    expect(app.state.snapshot.todayOutcomeByKey, isEmpty);
    expect(find.text('○ Amlodipine'), findsOneWidget);
    expect(feedback(), findsNothing);
    expect(enabled(tester, button('Amlodipine', '08:00', 'TAKEN')), isTrue); // not left busy
  });

  testWidgets('shows at most 4 doses, in list order', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await app.controller.updateReminder(
      app.reminderId('Amlodipine'),
      times: const ['08:00', '14:00', '20:00'],
      active: true,
    );
    await tester.pumpAndSettle();
    // Amlodipine 08:00, 14:00, 20:00 and Metformin 08:00; Metformin 21:00 is cut.
    expect(find.text('ले ली'), findsNWidgets(4));
    expect(find.text('21:00'), findsNothing);
    expect(find.text('20:00'), findsOneWidget);
  });

  testWidgets('"दवा रिमाइंडर" opens the reminder window', (tester) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await tester.tap(find.byKey(const Key('todays-medicines-manage')));
    await tester.pumpAndSettle();
    expect(manageTaps, 1);
  });

  testWidgets('the saved line starts empty again after leaving the chat tab, as the PWA builds the tab again', (
    tester,
  ) async {
    await pumpChat(tester);
    await app.withReminders(tester);
    await tester.tap(button('Amlodipine', '08:00', 'TAKEN'));
    await tester.pumpAndSettle();
    expect(feedback(), findsOneWidget);
    visible.value = false;
    await tester.pumpAndSettle();
    visible.value = true;
    await tester.pumpAndSettle();
    expect(feedback(), findsNothing);
    expect(find.text('✓ Amlodipine'), findsOneWidget); // the saved dose itself stays
  });
}
