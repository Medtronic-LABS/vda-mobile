import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_tab.dart';

import '../../../helpers/test_fakes.dart';
import 'reminders_harness.dart';

// The Medicines tab (RemindersTab.tsx): which cards show, and what each button does. The look is the NEW DESIGN.
void main() {
  late RemindersHarness app;
  late int opened;
  late int toPhoto;

  setUp(() {
    app = RemindersHarness();
    opened = 0;
    toPhoto = 0;
  });

  Future<void> pumpTab(WidgetTester tester, {String lang = 'hi'}) => app.pump(
    tester,
    MedicinesTab(onOpenReminders: () => opened++, onSendPrescription: () => toPhoto++, now: () => harnessNow),
    lang: lang,
  );

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tapKey(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  group('which cards show (RemindersTab.tsx:126-140, 195-389)', () {
    testWidgets('nothing yet: the empty card with its own upload button, nothing on the header', (tester) async {
      await pumpTab(tester);
      expect(find.text('मेरी दवाइयां व रिमाइंडर'), findsOneWidget);
      expect(find.text('अभी कोई दवा रिमाइंडर नहीं है।'), findsOneWidget);
      expect(find.text('डॉक्टर का पर्चा अपलोड करें या अपनी दवाइयां जोड़ें।'), findsOneWidget);
      expect(key('medicines-header-action'), findsNothing);
      expect(key('medicines-header-pending'), findsNothing);
      expect(key('medicines-today-card'), findsNothing);

      // KNOWN ISSUE #50 fixed (25 Dec 2026): it opens the prescription photo screen, not the reminder window.
      await tapKey(tester, 'medicines-empty-upload');
      expect(toPhoto, 1);
      expect(opened, 0);
    });

    testWidgets('a new upload being checked: the read-only card and the amber header tag', (tester) async {
      await pumpTab(tester);
      await app.statusCheck(
        tester,
        const CurrentPrescriptionState(
          latestSubmission: PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'REVIEW_REQUIRED',
            verificationStatus: 'PENDING_VERIFICATION',
            medications: [ExtractedMedicine(name: 'Telma 40', strength: '40 mg', frequency: 'OD', uncertain: true)],
            investigations: [ExtractedInvestigation(name: 'HbA1c')],
          ),
        ),
      );
      expect(find.text('आपकी नई पर्ची से मिली जानकारी'), findsOneWidget);
      expect(find.text('सत्यापन बाकी है'), findsOneWidget);
      expect(find.textContaining('कुछ लिखावट साफ़ नहीं है'), findsOneWidget);
      expect(find.text('Telma 40'), findsOneWidget);
      expect(find.text('40 mg'), findsOneWidget);
      expect(find.text('यह जानकारी स्पष्ट नहीं है'), findsOneWidget);
      expect(find.text('• HbA1c'), findsOneWidget);
      expect(find.textContaining('यह जानकारी AI ने आपकी अपलोड की हुई पर्ची से निकाली है।'), findsOneWidget);
      expect(find.text('जाँच जारी है'), findsOneWidget);
      expect(key('medicines-empty'), findsNothing);
      expect(key('medicines-pending-verification'), findsNothing, reason: 'the details card is shown instead');
    });

    testWidgets('checked but no details to show: the clock card', (tester) async {
      await pumpTab(tester);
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
      expect(find.textContaining('आपकी पर्ची स्वास्थ्यकर्मी की जाँच में है।'), findsOneWidget);
      expect(find.text('जाँच जारी है'), findsOneWidget);
    });

    testWidgets('a rejected upload: the red card, and both buttons go back to the chat', (tester) async {
      await pumpTab(tester);
      await app.statusCheck(
        tester,
        const CurrentPrescriptionState(
          latestSubmission: PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'EXTRACTED',
            verificationStatus: 'REJECTED',
            patientReviewReason: 'नाम पर्ची से मेल नहीं खाता।',
          ),
        ),
      );
      expect(find.text('पर्ची स्वीकार नहीं हुई'), findsOneWidget);
      expect(find.text('नाम पर्ची से मेल नहीं खाता।'), findsOneWidget);
      expect(find.textContaining('कारण समझने के लिए स्वास्थ्यकर्मी से संपर्क करें।'), findsOneWidget);
      expect(key('medicines-empty'), findsNothing);

      await tapKey(tester, 'medicines-submit-again');
      expect(toPhoto, 1);
      expect(find.text('पर्ची अपलोड करें'), findsOneWidget, reason: 'the header button');
      await tapKey(tester, 'medicines-header-action');
      expect(toPhoto, 2);
      expect(opened, 0);
    });

    testWidgets('a clearer photo is needed: its own title and the general reason', (tester) async {
      await pumpTab(tester);
      await app.statusCheck(
        tester,
        const CurrentPrescriptionState(
          latestSubmission: PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'EXTRACTED',
            verificationStatus: 'NEEDS_RESUBMISSION',
          ),
        ),
      );
      expect(find.text('पर्ची की साफ़ फोटो चाहिए'), findsOneWidget);
      expect(find.text('स्वास्थ्यकर्मी को पर्ची की साफ़ फोटो या PDF चाहिए।'), findsOneWidget);
    });

    testWidgets('a verified plan with no times yet: its medicines and the choose-times buttons', (tester) async {
      await pumpTab(tester);
      await app.statusCheck(tester, CurrentPrescriptionState(activePlan: verifiedPlan()));
      expect(find.text('स्वास्थ्यकर्मी द्वारा सत्यापित दवाइयाँ'), findsOneWidget);
      expect(find.text('इन दवाइयों के लिए रिमाइंडर समय अभी नहीं चुना गया है।'), findsOneWidget);
      expect(find.text('Amlodipine'), findsOneWidget);
      expect(find.text('5 mg • once daily'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('रिमाइंडर समय चुनें'), findsNWidgets(2), reason: 'the header and the card');

      await tapKey(tester, 'medicines-configure');
      await tapKey(tester, 'medicines-header-action');
      expect(opened, 2);
    });

    testWidgets('the amber note when the reminders could not reach the chat', (tester) async {
      app.prescriptions.contextError = Exception('offline');
      await pumpTab(tester);
      await app.withReminders(tester);
      expect(find.text(contextSyncErrorText), findsOneWidget);
    });
  });

  group('the reminder list (RemindersTab.tsx:283-476)', () {
    testWidgets('the Today card, the next dose, and each dose with its picture and word', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      expect(find.text('आज की दवा प्रगति'), findsOneWidget);
      expect(find.text('0 / 3 दवाएँ लेने की पुष्टि'), findsOneWidget);
      expect(key('medicines-streak'), findsNothing);
      // It is 10:00: the next dose is Metformin at 21:00.
      expect(find.text('अगली खुराक: रात 9:00'), findsOneWidget);
      expect(find.text('सुबह 8:00'), findsNWidgets(2));
      expect(find.text('रात 9:00'), findsOneWidget);
      expect(find.text('स्वास्थ्यकर्मी द्वारा सत्यापित दवाइयाँ'), findsOneWidget);
      expect(find.text('रिमाइंडर समय चुनें'), findsOneWidget, reason: 'the header button only');
      expect(find.text('ले ली'), findsNWidgets(3));
      expect(find.text('नहीं ली'), findsNWidgets(3));
      expect(find.text('बाद में'), findsNWidgets(3));
      expect(find.text('सभी रिमाइंडर हटाएं'), findsOneWidget);
    });

    testWidgets('the week strip ends with today; nothing was due before the reminders started', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      expect(key('week-day-2026-12-09-open'), findsOneWidget);
      expect(key('week-day-2026-12-03-none'), findsOneWidget);
      expect(find.text('आज'), findsOneWidget);
      expect(find.text('मंगल'), findsOneWidget, reason: 'Tuesday 8 Dec');
    });

    testWidgets('Taken: saved, success chime, counted, and not saved twice', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      final amlodipine = app.reminderId('Amlodipine');
      await tapKey(tester, 'dose-TAKEN-$amlodipine-08:00');
      expect(app.state.snapshot.todayOutcomeByKey['$amlodipine:08:00'], 'TAKEN');
      expect(app.chime.played, ['success']);
      expect(find.text('1 / 3 दवाएँ लेने की पुष्टि'), findsOneWidget);
      expect(key('week-day-2026-12-09-open'), findsOneWidget);
      // The bar: a full-width grey track with a third of it filled, 12 high.
      final track = tester.getSize(key('medicines-progress-track'));
      final fill = tester.getSize(key('medicines-progress-fill'));
      expect(track.width, greaterThan(200));
      expect(fill.height, 12);
      expect(fill.width, moreOrLessEquals(track.width / 3, epsilon: 1));

      await tapKey(tester, 'dose-TAKEN-$amlodipine-08:00');
      expect(app.chime.played, ['success'], reason: 'a saved outcome cannot be tapped again');
    });

    testWidgets('all of today taken: the week strip fills today and the streak starts', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      final amlodipine = app.reminderId('Amlodipine');
      final metformin = app.reminderId('Metformin');
      for (final dose in ['$amlodipine-08:00', '$metformin-08:00', '$metformin-21:00']) {
        await tapKey(tester, 'dose-TAKEN-$dose');
      }
      expect(find.text('3 / 3 दवाएँ लेने की पुष्टि'), findsOneWidget);
      expect(find.text('1 दिन का अटूट नियम'), findsOneWidget);
      expect(key('week-day-2026-12-09-full'), findsOneWidget);
      expect(key('medicines-next-dose'), findsNothing);
    });

    testWidgets('Not taken is saved too, and can be changed to Taken', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      final metformin = app.reminderId('Metformin');
      await tapKey(tester, 'dose-NOT_TAKEN-$metformin-08:00');
      expect(app.state.snapshot.todayOutcomeByKey['$metformin:08:00'], 'NOT_TAKEN');
      await tapKey(tester, 'dose-TAKEN-$metformin-08:00');
      expect(app.state.snapshot.todayOutcomeByKey['$metformin:08:00'], 'TAKEN');
      expect(app.chime.played, ['success', 'success']);
    });

    testWidgets('Later: no chime; a second one the same day fails without a word (known issue #51)', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      final metformin = app.reminderId('Metformin');
      await tapKey(tester, 'dose-LATER-$metformin-21:00');
      await tapKey(tester, 'dose-LATER-$metformin-21:00');
      expect(tester.takeException(), isNull);
      expect(app.chime.played, isEmpty);
      expect(app.state.snapshot.todayOutcomeByKey, isEmpty, reason: 'Later saves no outcome');
    });

    testWidgets('the delete button removes a reminder at once, with the start chime (known issue #51)', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      final amlodipine = app.reminderId('Amlodipine');
      await tapKey(tester, 'reminder-delete-$amlodipine');
      expect(key('reminder-card-$amlodipine'), findsNothing);
      expect(app.state.snapshot.reminders.map((r) => r.medicineName), ['Metformin']);
      expect(app.chime.played, ['start']);
    });

    testWidgets('clear all asks first; OK only switches the reminders off (known issue #6)', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      await tapKey(tester, 'medicines-clear-all');
      expect(find.text('क्या आप वाकई सभी रिमाइंडर हटाना चाहते हैं?'), findsOneWidget);
      await tapKey(tester, 'confirm-cancel');
      expect(app.state.snapshot.reminders.every((r) => r.active), isTrue);
      expect(app.chime.played, isEmpty);

      await tapKey(tester, 'medicines-clear-all');
      await tapKey(tester, 'confirm-ok');
      expect(app.state.snapshot.reminders, hasLength(2), reason: 'nothing is deleted');
      expect(app.state.snapshot.reminders.any((r) => r.active), isFalse);
      expect(find.text('बंद'), findsNWidgets(2));
      expect(app.chime.played, ['start']);
      expect(key('medicines-today-card'), findsOneWidget);
      expect(key('medicines-week-strip'), findsNothing, reason: 'no reminder is on');
    });

    testWidgets('KNOWN ISSUE #52: a rejected new upload hides the list of the running plan', (tester) async {
      await pumpTab(tester);
      await app.withReminders(tester);
      await app.statusCheck(
        tester,
        CurrentPrescriptionState(
          activePlan: verifiedPlan(),
          latestSubmission: const PrescriptionSubmission(
            id: 'rec-2',
            extractionStatus: 'EXTRACTED',
            verificationStatus: 'REJECTED',
          ),
        ),
      );
      expect(find.text('पर्ची स्वीकार नहीं हुई'), findsOneWidget);
      expect(key('medicines-today-card'), findsOneWidget);
      expect(key('reminder-card-${app.reminderId('Amlodipine')}'), findsNothing);
      expect(key('medicines-clear-all'), findsNothing);
    });
  });

  group('notifications (RemindersTab.tsx:318-332)', () {
    testWidgets('not allowed yet: the callout and its button, which asks the phone', (tester) async {
      app = RemindersHarness(alarms: FakeReminderNotifications(granted: false, grantOnRequest: false));
      await pumpTab(tester);
      await app.withReminders(tester); // saving asks once; the patient says no
      expect(find.text('नोटिफिकेशन बंद हैं। समय पर अलर्ट पाने के लिए अनुमति दें।'), findsOneWidget);
      app.alarms.grantOnRequest = true;
      await tapKey(tester, 'medicines-enable-notifications');
      expect(app.alarms.permissionRequests, 2);
      expect(key('medicines-notification-callout'), findsNothing);
    });

    testWidgets('a phone that cannot schedule them: the text without a button', (tester) async {
      app = RemindersHarness(alarms: FakeReminderNotifications(supported: false));
      await pumpTab(tester);
      await app.withReminders(tester); // the PWA finds out when reminders are saved
      expect(find.textContaining('इस ब्राउज़र में डिवाइस नोटिफिकेशन शेड्यूल नहीं किए जा सकते।'), findsOneWidget);
      expect(key('medicines-enable-notifications'), findsNothing);
    });
  });

  testWidgets('English texts', (tester) async {
    await pumpTab(tester, lang: 'en');
    await app.withReminders(tester);
    expect(find.text('My Medicines & Reminders'), findsOneWidget);
    expect(find.text("Today's Medicine Adherence"), findsOneWidget);
    expect(find.text('0 / 3 doses marked taken'), findsOneWidget);
    expect(find.text('Next dose: Night 9:00 PM'), findsOneWidget);
    expect(find.text('Morning 8:00 AM'), findsNWidgets(2));
    expect(find.text('Taken'), findsNWidgets(3));
    expect(find.text('Not taken'), findsNWidgets(3));
    expect(find.text('Later'), findsNWidgets(3));
    expect(find.text('Choose reminder times'), findsOneWidget);
    expect(find.text('Clear All Reminders'), findsOneWidget);
  });
}
