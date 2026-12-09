import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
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
      expect(find.text('+91 9876543210'), findsOneWidget);
      expect(find.textContaining('ABHA:'), findsNothing); // shown only when the patient has one
      expect(find.text('उम्र / लिंग'), findsOneWidget);
      expect(find.text('45 / M'), findsOneWidget);
      expect(find.text('स्थान'), findsOneWidget);
      expect(find.text('Faridabad'), findsOneWidget);
      expect(find.text('पसंदीदा भाषा'), findsNWidgets(2)); // card box label + language card title
      expect(find.text('हिन्दी'), findsOneWidget);
      expect(find.text('हिन्दी (Hindi)'), findsOneWidget);
      expect(find.text('स्थानीय दवा व पर्ची डेटा साफ़ करें'), findsOneWidget);
      expect(find.text('लॉग आउट (Sign Out)'), findsOneWidget);
    });

    testWidgets('English texts, the ABHA line and F for female', (tester) async {
      final profile = UserProfile.fromJson({
        ...userJson(language: 'en'),
        'gender': 'female',
        'abhaNumber': '91-1234-5678-9012',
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

    testWidgets('KNOWN ISSUE #12 copied: choosing English changes the screen only, with the start chime', (
      tester,
    ) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const Key('profile-lang-en')));
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);
      expect(chime.played, ['start']);
      expect(auth.profileUpdates, isEmpty); // not saved to the profile
    });
  });

  group('edit profile (ProfileTab.tsx:76-106, 285-412)', () {
    testWidgets('opens with the saved details; Save sends them with the screen language and closes', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      expect(find.text('Full Name'), findsOneWidget); // English only in the PWA (KNOWN ISSUE #40)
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
      expect(chime.played, ['success']);
      expect(find.text('Full Name'), findsNothing);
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

    testWidgets('KNOWN ISSUE #4 copied: an invalid age shows the PWA error and plays the error chime', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-age')), '0');
      await tapSave(tester);
      expect(find.text('Please enter a valid age (1-120)'), findsOneWidget);
      expect(chime.played, ['error']); // the chime player plays the success tone for 'error'
      expect(auth.profileUpdates, isEmpty);
    });

    testWidgets('an empty name is stopped before saving, like the browser required check', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-name')), '');
      await tapSave(tester);
      expect(find.text('Please fill out this field.'), findsOneWidget);
      expect(auth.profileUpdates, isEmpty);
      expect(chime.played, isEmpty);
    });

    testWidgets('a failed save keeps the form open with the error', (tester) async {
      auth.updateError = AppException('Update profile failed with status 400');
      await pumpProfile(tester);
      await openEditForm(tester);
      await tapSave(tester);
      expect(find.text('Update profile failed with status 400'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
    });

    testWidgets('shows "Saving..." while waiting for the server', (tester) async {
      auth.updateGate = Completer<void>();
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.ensureVisible(find.byKey(const Key('edit-profile-save')));
      await tester.tap(find.byKey(const Key('edit-profile-save')));
      await tester.pump();
      expect(find.text('Saving...'), findsOneWidget);

      auth.updateGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Full Name'), findsNothing);
    });

    testWidgets('Cancel closes the form; reopening keeps what was typed, as in the PWA', (tester) async {
      await pumpProfile(tester);
      await openEditForm(tester);
      await tester.enterText(find.byKey(const Key('edit-name')), 'Draft name');
      await tester.tap(find.byKey(const Key('edit-profile-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Full Name'), findsNothing);

      await openEditForm(tester);
      expect(fieldText(tester, 'edit-name'), 'Draft name');
      expect(auth.profileUpdates, isEmpty);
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
