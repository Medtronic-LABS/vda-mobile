import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_screen.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late RecordingChimePlayer chime;
  late FakeAuthService auth;
  UserProfile? authenticated;

  Future<void> pumpScreen(WidgetTester tester, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chimePlayerProvider.overrideWithValue(chime), authServiceProvider.overrideWithValue(auth)],
        child: MaterialApp(
          home: AuthScreen(currentLang: lang, onAuthenticated: (user) => authenticated = user),
        ),
      ),
    );
  }

  setUp(() {
    chime = RecordingChimePlayer();
    auth = FakeAuthService();
    authenticated = null;
  });

  testWidgets('shows Hindi by default, like the PWA', (tester) async {
    await pumpScreen(tester);
    expect(find.text('सेहत साथी'), findsOneWidget);
    expect(find.text('साइन इन'), findsOneWidget);
    expect(find.text('पुनः स्वागत है'), findsOneWidget);
    expect(find.text('लॉग इन करें'), findsOneWidget);
  });

  testWidgets('switching to English changes the texts and plays the start chime', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign In'), findsNWidgets(2)); // tab and button
    expect(chime.played, ['start']);
  });

  testWidgets('sign in: empty phone shows the Hindi message; KNOWN ISSUE #4 error plays "error"', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
    expect(find.text('कृपया 10-अंकीय मोबाइल नंबर दर्ज करें'), findsOneWidget);
    expect(chime.played, ['error']); // the player maps 'error' to the success tone, as the PWA does
  });

  testWidgets('sign in: short PIN shows the PIN message', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('phone')), '9876543210');
    await tester.enterText(find.byKey(const Key('pin')), '12');
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
    expect(find.text('कृपया अपना 4-अंकीय पिन दर्ज करें'), findsOneWidget);
  });

  testWidgets('sign in: success calls onAuthenticated and plays the success chime', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('phone')), '9876543210');
    await tester.enterText(find.byKey(const Key('pin')), '1234');
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
    expect(auth.logins.single, ('9876543210', '1234'));
    expect(authenticated?.id, 'user-1');
    expect(chime.played, ['success']);
  });

  // The live test (test/live) confirmed the real local backend refuses a wrong PIN with this exact error.
  testWidgets('sign in: a PIN refused by the server shows its error and stays on the login screen', (tester) async {
    auth.loginError = AppException('Login failed with status 401'); // KNOWN ISSUE #2 (copied)
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('phone')), '9999900001');
    await tester.enterText(find.byKey(const Key('pin')), '0000');
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
    expect(find.text('Login failed with status 401'), findsOneWidget);
    expect(authenticated, isNull);
    expect(chime.played, ['error']);
  });

  testWidgets('sign up shows the extra fields, defaults and privacy note', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('नया खाता बनाएं'));
    await tester.pumpAndSettle();
    expect(find.text('प्रोफ़ाइल बनाएं'), findsOneWidget);
    expect(find.text('पूरा नाम'), findsOneWidget);
    expect(find.text('पुरुष'), findsOneWidget); // default gender
    expect(find.text('Haryana'), findsOneWidget); // default state
    expect(find.text('Gurugram'), findsOneWidget); // default district (KNOWN ISSUE #39, copied)
    expect(find.textContaining('VDA सेवा द्वारा सुरक्षित'), findsOneWidget);
  });

  testWidgets('sign up: changing state resets the district to that state\'s first one', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('नया खाता बनाएं'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Haryana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delhi').last);
    await tester.pumpAndSettle();
    expect(find.text('New Delhi'), findsOneWidget);
  });

  testWidgets('sign up: validation order and messages match the PWA', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('नया खाता बनाएं'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('phone')), '9876543210');
    await tester.tap(find.text('खाता बनाएं व आगे बढ़ें'));
    await tester.pumpAndSettle();
    expect(find.text('कृपया अपना पूरा नाम दर्ज करें'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Ramesh');
    await tester.enterText(find.byKey(const Key('pin')), '1234');
    await tester.tap(find.text('खाता बनाएं व आगे बढ़ें'));
    await tester.pumpAndSettle();
    expect(find.text('कृपया सही उम्र दर्ज करें (1-120)'), findsOneWidget);
  });
}
