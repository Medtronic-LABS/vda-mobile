import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:sehat_saathi/features/profile/presentation/profile_screen.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeAuthService auth;
  late RecordingChimePlayer chime;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpProfile(WidgetTester tester, {String lang = 'hi', UserProfile? profile}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final shown = profile ?? user;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(shown)),
          authServiceProvider.overrideWithValue(auth),
          chimePlayerProvider.overrideWithValue(chime),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
        ],
        child: MaterialApp(
          home: Scaffold(body: ProfileScreen(user: shown)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openEditForm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('profile-edit')));
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('edit-profile-save')));
    await tester.tap(find.byKey(const Key('edit-profile-save')));
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

  setUp(() {
    auth = FakeAuthService();
    chime = RecordingChimePlayer();
  });

  group('what the patient sees (ProfileTab.tsx:167-282)', () {
    testWidgets('the Hindi header, patient card, language card and buttons', (tester) async {
      await pumpProfile(tester);
      expect(find.text('मेरी प्रोफ़ाइल'), findsOneWidget);
      expect(find.text('प्रोफ़ाइल बदलें'), findsOneWidget);
      expect(find.text('Test Patient'), findsOneWidget);
      expect(find.text('+91 9000000001'), findsOneWidget);
      expect(find.textContaining('ABHA:'), findsNothing); // shown only when the patient has one
      expect(find.text('उम्र / लिंग'), findsOneWidget);
      expect(find.text('45 / M'), findsOneWidget);
      expect(find.text('स्थान'), findsOneWidget);
      expect(find.text('Faridabad'), findsOneWidget);
      expect(find.text('पसंदीदा भाषा'), findsNWidgets(2)); // card box label + language card title
      expect(find.text('हिन्दी'), findsOneWidget);
      expect(find.text('हिन्दी (Hindi)'), findsOneWidget);
      expect(find.text('MPIN बदलें'), findsOneWidget);
      expect(find.text('स्थानीय दवा व पर्ची डेटा साफ़ करें'), findsOneWidget);
      expect(find.text('लॉग आउट (Sign Out)'), findsOneWidget);
    });

    testWidgets('English texts, the ABHA line and F for female', (tester) async {
      final profile = UserProfile.fromJson({
        ...userJson(language: 'en'),
        'gender': 'female',
        'abha_number': '91-1234-5678-9012',
      });
      await pumpProfile(tester, lang: 'en', profile: profile);
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('ABHA: 91-1234-5678-9012'), findsOneWidget);
      expect(find.text('45 / F'), findsOneWidget);
      expect(find.text('English'), findsNWidgets(2)); // saved language box + language button
      expect(find.text('Clear Local Prescription & Reminder Data'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });

    testWidgets('choosing English changes the screen and saves the language to the profile (was #12)', (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-lang-en')));
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);
      expect(chime.played, ['start']);
      expect(auth.profileUpdates.single.toJson(), {'language': 'en'});
    });

    testWidgets('choosing the language the profile already has saves nothing', (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-lang-hi')));
      await tester.pumpAndSettle();
      expect(auth.profileUpdates, isEmpty);
    });

    testWidgets('a failed language save keeps the new screen language', (tester) async {
      auth.updateError = const AuthException(AuthFailure.network);
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-lang-en')));
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);
    });
  });

  group('edit profile (ProfileTab.tsx:76-106, 285-412)', () {
    testWidgets('opens with the saved details; Save sends them with the screen language and closes', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      expect(find.text('पूरा नाम'), findsOneWidget); // Hindi labels now (English only in the PWA, #40)
      expect(fieldText(tester, 'edit-name'), 'Test Patient');
      expect(fieldText(tester, 'edit-age'), '45');

      await tester.enterText(find.byKey(const Key('edit-name')), '  Ramesh Kumar ');
      await tapSave(tester);

      final update = auth.profileUpdates.single;
      expect(update.fullName, 'Ramesh Kumar'); // trimmed
      expect(update.age, 45);
      expect(update.gender, 'male');
      expect(update.state, 'Haryana');
      expect(update.district, 'Faridabad');
      expect(update.language, 'hi');
      expect(update.abhaNumber, isNull);
      expect(update.setAbha, isTrue);
      expect(chime.played, ['success']);
      expect(find.text('पूरा नाम'), findsNothing);
    });

    testWidgets('an emptied ABHA box removes the number (it was kept before, #43)', (tester) async {
      await pumpProfile(tester, profile: UserProfile.fromJson({...userJson(), 'abha_number': '91-1234-5678-9012'}));
      await openEditForm(tester);
      expect(fieldText(tester, 'edit-abha'), '91-1234-5678-9012');
      await tester.enterText(find.byKey(const Key('edit-abha')), '');
      await tapSave(tester);
      expect(auth.profileUpdates.single.toJson()['abha_number'], isNull);
      expect(auth.profileUpdates.single.toJson().containsKey('abha_number'), isTrue);
    });

    testWidgets('an ABHA number is sent as its 14 digits; a short one is refused before saving', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-abha')), '12-3456');
      await tapSave(tester);
      expect(find.text('ABHA नंबर 14 अंकों का होता है'), findsOneWidget);
      expect(auth.profileUpdates, isEmpty);

      await tester.enterText(find.byKey(const Key('edit-abha')), '12 3456 7890 1234');
      await tapSave(tester);
      expect(auth.profileUpdates.single.abhaNumber, '12345678901234');
    });

    testWidgets('choosing a new state selects its first district', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.tap(find.byKey(const Key('edit-state')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delhi').last);
      await tester.pumpAndSettle();
      expect(find.text('New Delhi'), findsOneWidget);

      await tapSave(tester);
      expect(auth.profileUpdates.single.state, 'Delhi');
      expect(auth.profileUpdates.single.district, 'New Delhi');
    });

    testWidgets('KNOWN ISSUE #4 copied: an invalid age shows its message and plays the error chime', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-age')), '0');
      await tapSave(tester);
      expect(find.text('कृपया सही उम्र दर्ज करें (1-120)'), findsOneWidget);
      expect(chime.played, ['error']); // the chime player plays the success tone for 'error'
      expect(auth.profileUpdates, isEmpty);
    });

    testWidgets('a name shorter than 2 letters is stopped before saving', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-name')), ' A ');
      await tapSave(tester);
      expect(find.text('कृपया अपना पूरा नाम दर्ज करें (कम से कम 2 अक्षर)'), findsOneWidget);
      expect(auth.profileUpdates, isEmpty);
    });

    testWidgets('a failed save keeps the form open with its own message', (tester) async {
      auth.updateError = const AuthException(AuthFailure.unavailable);
      await pumpProfile(tester);
      await openEditForm(tester);
      await tapSave(tester);
      expect(find.text('सेवा अभी उपलब्ध नहीं है। थोड़ी देर बाद फिर कोशिश करें।'), findsOneWidget);
      expect(find.text('पूरा नाम'), findsOneWidget);
    });

    testWidgets('shows "Saving..." while waiting for the server', (tester) async {
      auth.updateGate = Completer<void>();
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.ensureVisible(find.byKey(const Key('edit-profile-save')));
      await tester.tap(find.byKey(const Key('edit-profile-save')));
      await tester.pump();
      expect(find.text('सहेज रहे हैं...'), findsOneWidget);

      auth.updateGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('पूरा नाम'), findsNothing);
    });

    testWidgets('Cancel closes the form; reopening keeps what was typed, as in the PWA', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-name')), 'Draft name');
      await tester.tap(find.byKey(const Key('edit-profile-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('पूरा नाम'), findsNothing);

      await openEditForm(tester);
      expect(fieldText(tester, 'edit-name'), 'Draft name');
      expect(auth.profileUpdates, isEmpty);
    });
  });

  group('change MPIN (POST /rx/patient/mpin)', () {
    Future<void> openChangeMpin(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('profile-change-mpin')));
      await tester.tap(find.byKey(const Key('profile-change-mpin')));
      await tester.pumpAndSettle();
    }

    Future<void> fillAndSave(WidgetTester tester, String current, String next, String confirm) async {
      await tester.enterText(find.byKey(const Key('change-mpin-current')), current);
      await tester.enterText(find.byKey(const Key('change-mpin-new')), next);
      await tester.enterText(find.byKey(const Key('change-mpin-confirm')), confirm);
      await tester.ensureVisible(find.byKey(const Key('change-mpin-save')));
      await tester.tap(find.byKey(const Key('change-mpin-save')));
      await tester.pumpAndSettle();
    }

    String errorText(WidgetTester tester) => tester
        .widget<Text>(find.descendant(of: find.byKey(const Key('change-mpin-error')), matching: find.byType(Text)))
        .data!;

    testWidgets('the new MPIN twice; a change closes the form and says it changed', (tester) async {
      await pumpProfile(tester);
      await openChangeMpin(tester);
      expect(find.text('अभी वाला MPIN'), findsOneWidget);
      expect(find.text('नया MPIN (4 या 6 अंक)'), findsOneWidget);
      expect(find.text('नया MPIN फिर से डालें'), findsOneWidget);

      await fillAndSave(tester, '2580', '385920', '385920');

      expect(auth.mpinChanges.single, ('2580', '385920'));
      expect(find.byKey(const Key('change-mpin-save')), findsNothing);
      expect(find.text('आपका MPIN बदल गया है। अगली बार नए MPIN से साइन इन करें।'), findsOneWidget);
      expect(chime.played, ['success']);
    });

    testWidgets('checks before sending: length, easy to guess, the two new ones, same as now', (tester) async {
      await pumpProfile(tester);
      await openChangeMpin(tester);

      await fillAndSave(tester, '25', '385920', '385920');
      expect(errorText(tester), 'MPIN 4 या 6 अंकों का होना चाहिए');

      await fillAndSave(tester, '2580', '1111', '1111');
      expect(errorText(tester), 'यह MPIN आसानी से पता लग सकता है (जैसे 1111 या 1234)। कोई दूसरा MPIN चुनें।');

      await fillAndSave(tester, '2580', '385920', '385921');
      expect(errorText(tester), 'दोनों नए MPIN एक जैसे नहीं हैं।');

      await fillAndSave(tester, '2580', '2580', '2580');
      expect(errorText(tester), 'नया MPIN पुराने से अलग होना चाहिए।');

      expect(auth.mpinChanges, isEmpty);
    });

    testWidgets('a wrong current MPIN keeps the form open with its message', (tester) async {
      auth.changeMpinError = const AuthException(AuthFailure.currentMpinWrong);
      await pumpProfile(tester);
      await openChangeMpin(tester);
      await fillAndSave(tester, '0000', '385920', '385920');
      expect(errorText(tester), 'अभी वाला MPIN गलत है।');
      expect(find.byKey(const Key('change-mpin-save')), findsOneWidget);
      expect(find.textContaining('आपका MPIN बदल गया'), findsNothing);
    });

    testWidgets('Cancel closes the form and forgets what was typed', (tester) async {
      await pumpProfile(tester);
      await openChangeMpin(tester);
      await tester.enterText(find.byKey(const Key('change-mpin-current')), '2580');
      await tester.tap(find.byKey(const Key('change-mpin-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-mpin-save')), findsNothing);

      await openChangeMpin(tester);
      expect(fieldText(tester, 'change-mpin-current'), isEmpty);
    });
  });

  group('log out and clear data (ProfileTab.tsx:108-128)', () {
    testWidgets('log out asks first: Cancel stays signed in, OK signs out with the start chime', (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      expect(find.text('Are you sure you want to sign out?'), findsOneWidget); // English only (KNOWN ISSUE #38)
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(auth.logouts, 0);

      await tester.tap(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-ok')));
      await tester.pumpAndSettle();
      expect(auth.logouts, 1);
      expect(chime.played, ['start']);
    });

    testWidgets('a failed log out shows the Hindi error line', (tester) async {
      auth.logoutError = AppException('storage failed');
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-ok')));
      await tester.pumpAndSettle();
      expect(find.text('साइन आउट नहीं हो पाया। कृपया फिर कोशिश करें।'), findsOneWidget);
    });

    testWidgets('clear local data asks first, then plays the start chime', (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-clear-data')));
      await tester.pumpAndSettle();
      expect(find.text('Clear all local prescriptions and medicine reminders from this phone?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-ok')));
      await tester.pumpAndSettle();
      expect(chime.played, ['start']);
    });
  });
}
