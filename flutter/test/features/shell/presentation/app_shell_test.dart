import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/shell/presentation/app_shell.dart';

import '../../../helpers/test_fakes.dart';

class _FixedLanguage extends LanguageController {
  _FixedLanguage(this.initial);

  final String initial;

  @override
  String build() => initial;
}

void main() {
  late RecordingChimePlayer chime;
  late FakeAuthService auth;
  final user = UserProfile.fromJson(userJson());

  Future<void> pumpShell(WidgetTester tester, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chimePlayerProvider.overrideWithValue(chime),
          authServiceProvider.overrideWithValue(auth),
          languageProvider.overrideWith(() => _FixedLanguage(lang)),
        ],
        child: MaterialApp(home: AppShell(user: user)),
      ),
    );
  }

  setUp(() {
    chime = RecordingChimePlayer();
    auth = FakeAuthService();
  });

  testWidgets('shows the four live tabs with the PWA Hindi labels, chat first', (tester) async {
    await pumpShell(tester);
    expect(find.text('सेहत साथी'), findsNWidgets(2)); // tab label + chat page title
    expect(find.text('दवाइयां'), findsOneWidget);
    expect(find.text('अस्पताल व योजनाएं'), findsOneWidget);
    expect(find.text('प्रोफाइल'), findsOneWidget);
    expect(find.text('मेरी रिपोर्ट'), findsNothing); // Reports is switched off in the PWA too
  });

  testWidgets('English labels match the PWA', (tester) async {
    await pumpShell(tester, lang: 'en');
    expect(find.text('Medicines'), findsOneWidget);
    expect(find.text('Facilities & Schemes'), findsOneWidget);
    expect(find.text('ABHA Profile'), findsOneWidget);
  });

  testWidgets('tapping a tab switches the page and plays the start chime', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('tab-reminders')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Medicines and reminders'), findsOneWidget);
    expect(chime.played, ['start']);
  });

  testWidgets('the profile tab opens the real Profile screen', (tester) async {
    await pumpShell(tester);
    expect(find.text('मेरी प्रोफ़ाइल'), findsNothing); // built only while open, as in the PWA
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('मेरी प्रोफ़ाइल'), findsOneWidget);
    expect(find.text('+91 9876543210'), findsOneWidget);
  });

  testWidgets('no warning banner when the login was saved securely', (tester) async {
    await pumpShell(tester);
    expect(find.textContaining('सुरक्षित रूप से सेव नहीं हो पाया'), findsNothing);
  });

  testWidgets('shows the Hindi warning banner when the login could not be saved securely', (tester) async {
    auth.persisted = false;
    await pumpShell(tester);
    expect(find.textContaining('सुरक्षित रूप से सेव नहीं हो पाया'), findsOneWidget);
  });
}
