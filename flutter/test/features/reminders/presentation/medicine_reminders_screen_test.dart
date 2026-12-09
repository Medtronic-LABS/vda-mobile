import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicine_reminders_screen.dart';

import '../../../helpers/test_fakes.dart';
import 'reminders_harness.dart';

/// Phone storage that can be made to fail.
class _FlakyStorage extends MemoryReminderStoreStorage {
  bool failWrites = false;

  @override
  Future<void> write(String value) async {
    if (failWrites) throw Exception('disk full');
    await super.write(value);
  }
}

// The reminder window (MedicineRemindersModal.tsx): reviewing a prescription and saving times (draft mode), and
// managing saved reminders (manage mode). The look is the NEW DESIGN.
void main() {
  late RemindersHarness app;
  late int closed;
  late List<String> pickedTimes;

  setUp(() {
    app = RemindersHarness();
    closed = 0;
    pickedTimes = [];
  });

  /// The phone's time picker, answering from [pickedTimes] in order; null (cancel) when empty.
  Future<String?> pickTime(BuildContext context, String current) async =>
      pickedTimes.isEmpty ? null : pickedTimes.removeAt(0);

  Future<void> pumpScreen(WidgetTester tester, {String lang = 'hi'}) => app.pump(
    tester,
    MedicineRemindersScreen(onClose: () => closed++, pickTime: pickTime),
    lang: lang,
  );

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tapKey(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  /// Opens the screen the way the Medicines tab does, for a verified plan with no times yet.
  Future<void> openForVerifiedPlan(WidgetTester tester, {List<PrescriptionMedicine>? medications}) async {
    await pumpScreen(tester);
    await app.statusCheck(tester, CurrentPrescriptionState(activePlan: verifiedPlan(medications: medications)));
    expect(await app.controller.openReminderConfiguration(), isTrue);
    await tester.pumpAndSettle();
  }

  testWidgets('the header, and X closes', (tester) async {
    await pumpScreen(tester);
    expect(find.text('दवा रिमाइंडर'), findsOneWidget);
    expect(find.text('रिमाइंडर का चुना समय इस फोन में सेव रहता है।'), findsOneWidget);
    await tapKey(tester, 'reminders-close');
    expect(closed, 1);
  });

  group('draft mode (MedicineRemindersModal.tsx:88-111)', () {
    testWidgets('a verified plan: every medicine off at first, with the verified text', (tester) async {
      await openForVerifiedPlan(tester);
      expect(find.text('इस पर्ची में डॉक्टर ने ये दवाइयाँ लिखी हैं:'), findsOneWidget);
      expect(find.textContaining('यह डॉक्टर द्वारा लिखा समय नहीं है।'), findsOneWidget);
      expect(find.text('Amlodipine'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('रिमाइंडर'), findsNWidgets(2));
      expect(find.text('समय चुनें'), findsNothing, reason: 'times show only for a medicine that is switched on');
      expect(find.text('रिमाइंडर का समय सेव करें'), findsOneWidget);
    });

    testWidgets('the checks before saving, then the saved reminders in manage mode', (tester) async {
      await openForVerifiedPlan(tester);
      final draft = app.state.draft!;
      final amlodipine = draft.medicines.first.id;

      await tapKey(tester, 'reminders-save');
      expect(find.text('कम से कम एक दवा चुनें।'), findsOneWidget);

      await tapKey(tester, 'draft-enable-$amlodipine');
      expect(find.text('समय चुनें'), findsOneWidget, reason: 'one empty dose time');
      await tapKey(tester, 'reminders-save');
      expect(find.text('हर चुनी हुई दवा का समय भरें और अनिश्चित जानकारी की पुष्टि करें।'), findsOneWidget);

      pickedTimes = ['08:30'];
      await tapKey(tester, 'draft-time-$amlodipine-0');
      expect(find.text('सुबह 8:30'), findsOneWidget);

      await tapKey(tester, 'reminders-save');
      final reminders = app.state.snapshot.reminders;
      // As in the PWA, a medicine left off is saved too: switched off, with no times.
      expect(reminders.map((r) => '${r.medicineName} ${r.times} ${r.active ? 'on' : 'off'}'), [
        'Amlodipine [08:30] on',
        'Metformin [] off',
      ]);
      expect(app.state.draft, isNull);
      expect(key('manage-reminder-${reminders.first.id}'), findsOneWidget, reason: 'now in manage mode');
      expect(app.prescriptions.contextCalls.last.reminders.single.times, ['08:30']);
    });

    testWidgets('cancelling the time picker changes nothing', (tester) async {
      await openForVerifiedPlan(tester);
      final amlodipine = app.state.draft!.medicines.first.id;
      await tapKey(tester, 'draft-enable-$amlodipine');
      await tapKey(tester, 'draft-time-$amlodipine-0');
      expect(find.text('समय चुनें'), findsOneWidget);
    });

    testWidgets('unclear information must be confirmed', (tester) async {
      await openForVerifiedPlan(tester, medications: [verifiedMedicine('Telma', confidence: 'LOW')]);
      // KNOWN ISSUE #8: with an unconfirmed medicine the plan is not active yet, so the window shows the server's
      // draft, where verified medicines start switched on.
      final telma = app.state.draft!.medicines.single;
      expect(telma.requiresConfirmation, isTrue);
      expect(telma.enabled, isTrue);
      pickedTimes = ['21:00'];
      await tapKey(tester, 'draft-time-${telma.id}-0');
      expect(find.text('रात 9:00'), findsOneWidget);
      expect(key('draft-confirm-${telma.id}'), findsOneWidget);

      await tapKey(tester, 'reminders-save');
      expect(find.text('हर चुनी हुई दवा का समय भरें और अनिश्चित जानकारी की पुष्टि करें।'), findsOneWidget);
      await tapKey(tester, 'draft-confirm-${telma.id}');
      await tapKey(tester, 'reminders-save');
      expect(app.state.snapshot.reminders.single.times, ['21:00']);
    });

    testWidgets('a failed save shows the Hindi notice and keeps the draft', (tester) async {
      final storage = _FlakyStorage();
      app = RemindersHarness(storage: storage);
      await openForVerifiedPlan(tester);
      final amlodipine = app.state.draft!.medicines.first.id;
      await tapKey(tester, 'draft-enable-$amlodipine');
      pickedTimes = ['08:00'];
      await tapKey(tester, 'draft-time-$amlodipine-0');
      storage.failWrites = true;
      await tapKey(tester, 'reminders-save');
      expect(find.text('रिमाइंडर अभी सेव नहीं हो पाए। कृपया फिर कोशिश करें।'), findsOneWidget);
      expect(app.state.draft, isNotNull);
      expect(find.text('रिमाइंडर का समय सेव करें'), findsOneWidget, reason: 'not stuck on "saving"');
    });

    testWidgets('KNOWN ISSUE #54: the next status check (every 60 s) replaces the open draft; the choices are lost', (
      tester,
    ) async {
      await openForVerifiedPlan(tester);
      final amlodipine = app.state.draft!.medicines.first;
      expect(amlodipine.enabled, isFalse, reason: 'the window opens with every medicine off');
      await tapKey(tester, 'draft-enable-${amlodipine.id}');
      pickedTimes = ['08:30'];
      await tapKey(tester, 'draft-time-${amlodipine.id}-0');
      expect(find.text('सुबह 8:30'), findsOneWidget);

      await app.statusCheck(tester, CurrentPrescriptionState(activePlan: verifiedPlan()));
      expect(find.text('सुबह 8:30'), findsNothing, reason: 'the chosen time is gone');
      expect(
        app.state.draft!.medicines.map((medicine) => medicine.enabled),
        everyElement(isTrue),
        reason: "the server's draft switches every verified medicine on",
      );
    });

    testWidgets('KNOWN ISSUE #53: a prescription still being checked is called unclear; no switches or save', (
      tester,
    ) async {
      await pumpScreen(tester);
      await app.statusCheck(
        tester,
        const CurrentPrescriptionState(
          latestSubmission: PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'EXTRACTED',
            verificationStatus: 'PENDING_VERIFICATION',
          ),
        ),
      );
      // Every unchecked draft is marked REVIEW_REQUIRED, so the "check pending" text never shows (copied).
      expect(find.text('पर्ची साफ़ नहीं पढ़ी गई। कृपया साफ़ फोटो दोबारा भेजें।'), findsOneWidget);
      expect(find.textContaining('पर्ची की जानकारी की जाँच बाकी है।'), findsNothing);
      expect(key('reminders-save'), findsNothing);
      expect(find.text('रिमाइंडर'), findsNothing);
    });

    testWidgets('a rejected prescription shows the health worker\'s reason', (tester) async {
      await pumpScreen(tester);
      await app.statusCheck(
        tester,
        const CurrentPrescriptionState(
          latestSubmission: PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'EXTRACTED',
            verificationStatus: 'REJECTED',
            patientReviewReason: 'पुरानी पर्ची है।',
          ),
        ),
      );
      expect(find.text('पुरानी पर्ची है।'), findsOneWidget);
    });
  });

  group('manage mode (MedicineRemindersModal.tsx:112-123)', () {
    testWidgets("today's count and the saved reminders", (tester) async {
      await pumpScreen(tester);
      await app.withReminders(tester);
      expect(find.text('आज की दवाइयाँ'), findsOneWidget);
      expect(find.text('आज 0/3 रिमाइंडर पूरे'), findsOneWidget);
      expect(find.text('चालू'), findsNWidgets(2));
      expect(find.text('समय 1'), findsOneWidget, reason: 'Metformin has two times');
      expect(find.text('समय 2'), findsOneWidget);
      expect(find.text('समय'), findsOneWidget, reason: 'Amlodipine has one');
      expect(find.text('सभी रिमाइंडर बंद करें'), findsOneWidget);
    });

    testWidgets('no reminders: the empty text', (tester) async {
      await pumpScreen(tester);
      expect(find.text('अभी कोई दवा रिमाइंडर नहीं है। पर्ची अपलोड करके रिमाइंडर जोड़ें।'), findsOneWidget);
      expect(key('reminders-disable-all'), findsNothing);
    });

    testWidgets('switching one off, and changing a time, are saved at once', (tester) async {
      await pumpScreen(tester);
      await app.withReminders(tester);
      final metformin = app.reminderId('Metformin');

      await tapKey(tester, 'manage-active-$metformin');
      expect(app.state.snapshot.reminders.firstWhere((r) => r.id == metformin).active, isFalse);
      expect(find.text('बंद'), findsOneWidget);

      pickedTimes = ['07:15'];
      await tapKey(tester, 'manage-time-$metformin-0');
      expect(app.state.snapshot.reminders.firstWhere((r) => r.id == metformin).times, ['07:15', '21:00']);
      expect(find.text('सुबह 7:15'), findsOneWidget);
    });

    testWidgets('remove deletes the reminder', (tester) async {
      await pumpScreen(tester);
      await app.withReminders(tester);
      final amlodipine = app.reminderId('Amlodipine');
      await tapKey(tester, 'manage-remove-$amlodipine');
      expect(app.state.snapshot.reminders.map((r) => r.medicineName), ['Metformin']);
    });

    testWidgets('disable all switches every reminder off, with no question (known issue #6)', (tester) async {
      await pumpScreen(tester);
      await app.withReminders(tester);
      await tapKey(tester, 'reminders-disable-all');
      expect(app.state.snapshot.reminders.any((r) => r.active), isFalse);
      expect(find.text('बंद'), findsNWidgets(2));
    });

    testWidgets('a failed change shows the Hindi notice', (tester) async {
      final storage = _FlakyStorage();
      app = RemindersHarness(storage: storage);
      await pumpScreen(tester);
      await app.withReminders(tester);
      storage.failWrites = true;
      await tapKey(tester, 'manage-active-${app.reminderId('Amlodipine')}');
      expect(find.text('रिमाइंडर अपडेट नहीं हो पाया।'), findsOneWidget);
    });

    testWidgets('English texts', (tester) async {
      await pumpScreen(tester, lang: 'en');
      await app.withReminders(tester);
      expect(find.text('Medicine reminders'), findsOneWidget);
      expect(find.text('Today’s medicines'), findsOneWidget);
      expect(find.text('0/3 reminders completed today'), findsOneWidget);
      expect(find.text('On'), findsNWidgets(2));
      expect(find.text('Morning 8:00 AM'), findsNWidgets(2));
      expect(find.text('Disable all reminders'), findsOneWidget);
    });
  });
}
