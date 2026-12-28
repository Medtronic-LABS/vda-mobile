import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_tab.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeMedicinesApi api;
  late RecordingChimePlayer chime;
  late int prescriptionOpens;
  late List<String> pickerAsked;
  String? pickerAnswer;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpTab(WidgetTester tester, {String lang = 'hi', bool load = true}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          medicinesApiProvider.overrideWithValue(api),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
          answerIdProvider.overrideWithValue(() => 'tap'),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MedicinesTab(
              onSendPrescription: () => prescriptionOpens++,
              pickTime: (context, current) async {
                pickerAsked.add(current);
                return pickerAnswer;
              },
            ),
          ),
        ),
      ),
    );
    if (load) {
      await ProviderScope.containerOf(tester.element(find.byType(MedicinesTab)))
          .read(medicinesControllerProvider.notifier)
          .load();
    }
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(Key(value));

  String? chosen(WidgetTester tester, String value) => tester.widget<Text>(key(value)).data;

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  setUp(() {
    api = FakeMedicinesApi(plan: samplePlan(), today: sampleToday());
    chime = RecordingChimePlayer();
    prescriptionOpens = 0;
    pickerAsked = [];
    pickerAnswer = null;
  });

  group('today', () {
    testWidgets('each time of day is one card with its medicines, dose and food, and three buttons', (tester) async {
      await pumpTab(tester);
      expect(find.text('मेरी दवाइयाँ'), findsOneWidget);
      expect(find.text('आज · 28/12'), findsOneWidget);
      expect(key('slot-morning'), findsOneWidget);
      expect(key('slot-morning-due'), findsOneWidget, reason: 'its time has come');
      expect(key('slot-night-due'), findsNothing);
      expect(find.descendant(of: key('slot-morning'), matching: find.text('Amlodipine 5 mg')), findsOneWidget);
      expect(find.descendant(of: key('slot-night'), matching: find.text('½ गोली · खाने के बाद')), findsOneWidget);
      for (final button in ['taken', 'later', 'not-taken']) {
        expect(key('slot-morning-$button'), findsOneWidget);
      }
    });

    testWidgets('"ले ली" sends the answer with the chime; the card shows it is taken', (tester) async {
      await pumpTab(tester);
      api.onToday = () => sampleToday(morning: DoseResponse.taken);
      await tester.tap(key('slot-morning-taken'));
      await tester.pumpAndSettle();
      expect(api.answers.single.response, DoseResponse.taken);
      expect(chime.played, ['success']);
      expect(key('slot-morning-answer'), findsOneWidget);
      expect(find.descendant(of: key('slot-morning-answer'), matching: find.text('ले ली')), findsOneWidget);
      expect(key('slot-morning-due'), findsNothing);
    });

    testWidgets('"बाद में" and "नहीं ली" are sent without the chime', (tester) async {
      await pumpTab(tester);
      await tester.tap(key('slot-morning-later'));
      await tester.pumpAndSettle();
      await tester.tap(key('slot-night-not-taken'));
      await tester.pumpAndSettle();
      expect(api.answers.map((a) => (a.slot, a.response)), [
        (DoseSlot.morning, DoseResponse.later),
        (DoseSlot.night, DoseResponse.notTaken),
      ]);
      expect(chime.played, isEmpty);
    });

    testWidgets('all taken says so', (tester) async {
      api.onToday = () => MedicinesToday(
        day: '2026-12-28',
        doses: [
          for (final dose in sampleToday().doses)
            TodayDose(
              lineId: dose.lineId,
              name: dose.name,
              slot: dose.slot,
              time: dose.time,
              response: DoseResponse.taken,
            ),
        ],
      );
      await pumpTab(tester);
      expect(key('medicines-all-taken'), findsOneWidget);
    });

    testWidgets('a failed answer is said on its card in English', (tester) async {
      await pumpTab(tester, lang: 'en');
      api.answerError = const MedicinesException(MedicinesFailure.refused);
      await tester.tap(key('slot-morning-taken'));
      await tester.pumpAndSettle();
      expect(find.text('This answer can no longer be changed.'), findsOneWidget);
    });

    testWidgets('no medicines today', (tester) async {
      api.onToday = () => const MedicinesToday(day: '2026-12-28');
      await pumpTab(tester);
      expect(key('medicines-none-today'), findsOneWidget);
    });
  });

  group('visits and tests', () {
    testWidgets('a visit after its date asks "did you go?"; the answer is sent and the card goes', (tester) async {
      api.onToday = () =>
          sampleToday(visits: const [TodayVisit(id: 7, isTest: false, dueDate: '2026-12-27', askIfDone: true)]);
      await pumpTab(tester);
      await scrollTo(tester, key('visit-7-yes'));
      api.onToday = sampleToday;
      await tester.tap(key('visit-7-yes'));
      await tester.pumpAndSettle();
      expect(api.visits.single, (followupId: 7, visited: true));
      expect(key('visit-7'), findsNothing);
    });

    testWidgets('a test card shows on its day with no question, and goes after it', (tester) async {
      api.onToday = () => sampleToday(
        visits: const [
          TodayVisit(id: 8, isTest: true, dueDate: '2026-12-28'),
          TodayVisit(id: 9, isTest: true, dueDate: '2026-12-27'),
        ],
      );
      await pumpTab(tester);
      await scrollTo(tester, key('visit-8'));
      expect(key('visit-8-yes'), findsNothing);
      expect(key('visit-9'), findsNothing);
    });
  });

  group('the medicine list', () {
    testWidgets('the checked prescription: medicines, when needed, and visits and tests to come', (tester) async {
      await pumpTab(tester);
      await scrollTo(tester, key('plan-medicine-2'));
      expect(find.text('ANM ने जाँचा हुआ पर्चा'), findsOneWidget);
      expect(find.descendant(of: key('plan-medicine-2'), matching: find.text('Metformin 500 mg')), findsOneWidget);
      expect(find.descendant(of: key('plan-medicine-2'), matching: find.textContaining('26/01 तक')), findsOneWidget);
      await scrollTo(tester, key('plan-upcoming'));
      expect(key('plan-as-needed'), findsOneWidget);
      expect(find.descendant(of: key('plan-as-needed'), matching: find.textContaining('Paracetamol')), findsOneWidget);
      expect(find.descendant(of: key('plan-upcoming'), matching: find.textContaining('FBS')), findsOneWidget);
    });

    testWidgets('"नया पर्चा भेजें" opens the prescription photo screen', (tester) async {
      await pumpTab(tester);
      await scrollTo(tester, key('medicines-send-prescription'));
      await tester.tap(key('medicines-send-prescription'));
      expect(prescriptionOpens, 1);
    });
  });

  group('loading', () {
    testWidgets('before the first answer: "loading"', (tester) async {
      await pumpTab(tester, load: false);
      expect(key('medicines-loading'), findsOneWidget);
    });

    testWidgets('a failed first load offers to try again', (tester) async {
      api.onPlan = () => throw const MedicinesException(MedicinesFailure.network);
      await pumpTab(tester);
      expect(key('medicines-load-failed'), findsOneWidget);
      api.onPlan = samplePlan;
      await tester.tap(key('medicines-retry'));
      await tester.pumpAndSettle();
      expect(key('slot-morning'), findsOneWidget);
    });

    testWidgets('no approved list yet: says so, with "try again"', (tester) async {
      api.onPlan = () => const MedicinePlan();
      api.onToday = () => const MedicinesToday(day: '2026-12-28');
      await pumpTab(tester);
      expect(key('medicines-no-plan'), findsOneWidget);
      expect(key('medicines-send-prescription'), findsNothing);
    });

    testWidgets('pulling down loads again', (tester) async {
      await pumpTab(tester);
      final before = api.todayCalls;
      await tester.fling(key('medicines-list'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(api.todayCalls, before + 1);
    });
  });

  group('reminder times', () {
    testWidgets('times still on their default: a card offers to choose them', (tester) async {
      api.onToday = () => sampleToday(needsTimes: true);
      await pumpTab(tester);
      expect(key('medicines-needs-times'), findsOneWidget);
      expect(find.descendant(of: key('medicines-needs-times'), matching: find.text('• सुबह · 8:00')), findsOneWidget);
      await tester.tap(key('medicines-choose-times'));
      await tester.pumpAndSettle();
      expect(key('reminder-times'), findsOneWidget);
    });

    testWidgets('only the times of day with medicines; a usual time is one tap; Save sends them all', (tester) async {
      await pumpTab(tester);
      await scrollTo(tester, key('medicines-change-times'));
      await tester.tap(key('medicines-change-times'));
      await tester.pumpAndSettle();

      expect(key('times-morning'), findsOneWidget);
      expect(key('times-night'), findsOneWidget);
      expect(key('times-afternoon'), findsNothing);
      expect(key('times-any'), findsNothing);
      expect(chosen(tester, 'times-morning-chosen'), '8:00');

      await tester.tap(key('times-morning-07:00'));
      await tester.pumpAndSettle();
      expect(chosen(tester, 'times-morning-chosen'), '7:00');

      api.onPlan = () => samplePlan(timesChosen: {DoseSlot.morning, DoseSlot.night});
      await tester.ensureVisible(key('reminder-times-save'));
      await tester.tap(key('reminder-times-save'));
      await tester.pumpAndSettle();
      expect(api.savedTimes.single, {DoseSlot.morning: '07:00', DoseSlot.night: '21:00'});
      expect(key('reminder-times'), findsNothing);
      expect(key('medicines-times-saved'), findsOneWidget);
    });

    testWidgets('"other time" asks the phone\'s clock; cancelling keeps the time', (tester) async {
      await pumpTab(tester);
      await scrollTo(tester, key('medicines-change-times'));
      await tester.tap(key('medicines-change-times'));
      await tester.pumpAndSettle();

      await tester.tap(key('times-night-other'));
      await tester.pumpAndSettle();
      expect(pickerAsked, ['21:00']);
      expect(chosen(tester, 'times-night-chosen'), '9:00');

      pickerAnswer = '22:45';
      await tester.tap(key('times-night-other'));
      await tester.pumpAndSettle();
      expect(chosen(tester, 'times-night-chosen'), '10:45');
    });

    testWidgets('a failed save stays on the screen and says why; back leaves without saving', (tester) async {
      await pumpTab(tester, lang: 'en');
      await scrollTo(tester, key('medicines-change-times'));
      await tester.tap(key('medicines-change-times'));
      await tester.pumpAndSettle();

      api.timesError = const MedicinesException(MedicinesFailure.network);
      await tester.ensureVisible(key('reminder-times-save'));
      await tester.tap(key('reminder-times-save'));
      await tester.pumpAndSettle();
      expect(key('reminder-times'), findsOneWidget);
      expect(find.text('The times were not saved. Check the internet and try again.'), findsOneWidget);

      await tester.tap(key('reminder-times-back'));
      await tester.pumpAndSettle();
      expect(key('reminder-times'), findsNothing);
      expect(key('medicines-times-saved'), findsNothing);
      expect(api.savedTimes, isEmpty);
    });
  });
}
