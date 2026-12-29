import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_screen.dart';

import '../../../helpers/test_fakes.dart';

/// Made-up test numbers only (90000xxxxx).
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

  Future<void> signIn(WidgetTester tester, String phone, String mpin) async {
    await tester.enterText(find.byKey(const Key('phone')), phone);
    await tester.enterText(find.byKey(const Key('pin')), mpin);
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
  }

  Future<void> openSignUp(WidgetTester tester) async {
    await tester.tap(find.text('नया खाता बनाएं'));
    await tester.pumpAndSettle();
  }

  Future<void> submitSignUp(WidgetTester tester) async {
    await tester.tap(find.text('खाता बनाएं व आगे बढ़ें'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    chime = RecordingChimePlayer();
    auth = FakeAuthService();
    authenticated = null;
  });

  testWidgets('shows Hindi by default, with the MPIN field and the forgot-MPIN line', (tester) async {
    await pumpScreen(tester);
    expect(find.text('सेहत साथी'), findsOneWidget);
    expect(find.text('साइन इन'), findsOneWidget);
    expect(find.text('पुनः स्वागत है'), findsOneWidget);
    expect(find.text('MPIN (4 या 6 अंक)'), findsOneWidget);
    expect(find.text('लॉग इन करें'), findsOneWidget);
    expect(find.text('MPIN भूल गए? अपनी ANM से संपर्क करें, वे नया MPIN बता देंगी।'), findsOneWidget);
  });

  testWidgets('switching to English changes the texts and plays the start chime', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign In'), findsNWidgets(2)); // tab and button
    expect(find.text('MPIN (4 or 6 digits)'), findsOneWidget);
    expect(find.text('Forgot your MPIN? Contact your ANM; they will give you a new one.'), findsOneWidget);
    expect(chime.played, ['start']);
  });

  testWidgets('sign in: empty phone shows the Hindi message; KNOWN ISSUE #4 error plays "error"', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('लॉग इन करें'));
    await tester.pumpAndSettle();
    expect(find.text('कृपया सही 10-अंकीय मोबाइल नंबर दर्ज करें'), findsOneWidget);
    expect(auth.logins, isEmpty);
    expect(chime.played, ['error']); // the player maps 'error' to the success tone, as the PWA does
  });

  testWidgets('sign in: an MPIN that is not 4 or 6 digits is refused before sending', (tester) async {
    await pumpScreen(tester);
    await signIn(tester, '9000000001', '12345');
    expect(find.text('MPIN 4 या 6 अंकों का होना चाहिए'), findsOneWidget);
    expect(auth.logins, isEmpty);
  });

  testWidgets('sign in: the MPIN box takes at most 6 digits', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('pin')), '12345678');
    expect(tester.widget<TextField>(find.byKey(const Key('pin'))).controller!.text, '123456');
  });

  testWidgets('sign in: 4 and 6 digits both work; success calls onAuthenticated', (tester) async {
    await pumpScreen(tester);
    await signIn(tester, '9000000001', '385920');
    expect(auth.logins.single, ('9000000001', '385920'));
    expect(authenticated?.id, 'user-1');
    expect(chime.played, ['success']);
  });

  testWidgets('sign in: each refusal shows its own message and stays on the sign-in screen', (tester) async {
    for (final (failure, text) in [
      (AuthFailure.wrongNumberOrMpin, 'मोबाइल नंबर या MPIN गलत है।'),
      (AuthFailure.locked, 'कई बार गलत MPIN डाला गया। 15 मिनट बाद फिर कोशिश करें।'),
      (AuthFailure.tooManyTries, 'इस नेटवर्क से बहुत बार कोशिश हुई। 15 मिनट बाद फिर कोशिश करें।'),
      (AuthFailure.network, 'इंटरनेट नहीं मिल रहा। कनेक्शन जाँचकर फिर कोशिश करें।'),
      (AuthFailure.unavailable, 'सेवा अभी उपलब्ध नहीं है। थोड़ी देर बाद फिर कोशिश करें।'),
    ]) {
      auth.loginError = AuthException(failure);
      await pumpScreen(tester);
      await signIn(tester, '9000000001', '2580');
      expect(find.text(text), findsOneWidget, reason: failure.name);
      expect(authenticated, isNull);
    }
  });

  testWidgets('sign up shows the extra fields, Faridabad as the district and the privacy note', (tester) async {
    await pumpScreen(tester);
    await openSignUp(tester);
    expect(find.text('प्रोफ़ाइल बनाएं'), findsOneWidget);
    expect(find.text('पूरा नाम'), findsOneWidget);
    expect(find.text('नया MPIN बनाएं (4 या 6 अंक)'), findsOneWidget);
    expect(find.text('पुरुष'), findsOneWidget); // default gender
    expect(find.text('Haryana'), findsOneWidget); // default state
    expect(find.text('Faridabad'), findsOneWidget); // the pilot district (was Gurugram, #39)
    expect(find.textContaining('VDA सेवा पर सुरक्षित'), findsOneWidget);
    expect(find.textContaining('MPIN भूल गए'), findsNothing);
  });

  testWidgets("sign up: changing state resets the district to that state's first one", (tester) async {
    await pumpScreen(tester);
    await openSignUp(tester);
    await tester.tap(find.text('Haryana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delhi').last);
    await tester.pumpAndSettle();
    expect(find.text('New Delhi'), findsOneWidget);
  });

  testWidgets('sign up: the checks run in order with their messages, before anything is sent', (tester) async {
    await pumpScreen(tester);
    await openSignUp(tester);

    await submitSignUp(tester);
    expect(find.text('कृपया अपना पूरा नाम दर्ज करें (कम से कम 2 अक्षर)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('name')), 'Ramesh Kumar');
    await submitSignUp(tester);
    expect(find.text('कृपया सही 10-अंकीय मोबाइल नंबर दर्ज करें'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phone')), '9000000001');
    await tester.enterText(find.byKey(const Key('pin')), '1234');
    await submitSignUp(tester);
    expect(find.text('यह MPIN आसानी से पता लग सकता है (जैसे 1111 या 1234)। कोई दूसरा MPIN चुनें।'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pin')), '2580');
    await submitSignUp(tester);
    expect(find.text('कृपया सही उम्र दर्ज करें (1-120)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('age')), '54');
    await tester.enterText(find.byKey(const Key('abha')), '12-3456');
    await submitSignUp(tester);
    expect(find.text('ABHA नंबर 14 अंकों का होता है'), findsOneWidget);

    expect(auth.signups, isEmpty);
  });

  testWidgets('sign up: sends the profile with the screen language and the ABHA digits', (tester) async {
    await pumpScreen(tester);
    await openSignUp(tester);
    await tester.enterText(find.byKey(const Key('name')), '  Lakshmi   Devi ');
    await tester.enterText(find.byKey(const Key('phone')), '9000000001');
    await tester.enterText(find.byKey(const Key('pin')), '2580');
    await tester.enterText(find.byKey(const Key('age')), '54');
    await tester.enterText(find.byKey(const Key('abha')), '12-3456-7890-1234');
    await submitSignUp(tester);

    final sent = auth.signups.single;
    expect(sent.fullName, 'Lakshmi Devi');
    expect(sent.phone, '9000000001');
    expect(sent.mpin, '2580');
    expect(sent.age, 54);
    expect(sent.gender, 'male');
    expect(sent.state, 'Haryana');
    expect(sent.district, 'Faridabad');
    expect(sent.language, 'hi');
    expect(sent.abhaNumber, '12345678901234');
    expect(authenticated?.id, 'user-1');
  });

  testWidgets('sign up: a number already registered moves to sign-in with the number kept', (tester) async {
    auth.signupError = const AuthException(AuthFailure.alreadyRegistered);
    await pumpScreen(tester);
    await openSignUp(tester);
    await tester.enterText(find.byKey(const Key('name')), 'Lakshmi Devi');
    await tester.enterText(find.byKey(const Key('phone')), '9000000001');
    await tester.enterText(find.byKey(const Key('pin')), '2580');
    await tester.enterText(find.byKey(const Key('age')), '54');
    await submitSignUp(tester);

    expect(find.text('यह मोबाइल नंबर पहले से रजिस्टर है। अपने MPIN से साइन इन करें।'), findsOneWidget);
    expect(find.text('पुनः स्वागत है'), findsOneWidget, reason: 'the sign-in form');
    expect(tester.widget<TextField>(find.byKey(const Key('phone'))).controller!.text, '9000000001');
    expect(tester.widget<TextField>(find.byKey(const Key('pin'))).controller!.text, isEmpty);
    expect(authenticated, isNull);
  });

  testWidgets('sign up: too many new accounts from the network has its own message', (tester) async {
    auth.signupError = const AuthException(AuthFailure.tooManyTries);
    await pumpScreen(tester);
    await openSignUp(tester);
    await tester.enterText(find.byKey(const Key('name')), 'Lakshmi Devi');
    await tester.enterText(find.byKey(const Key('phone')), '9000000001');
    await tester.enterText(find.byKey(const Key('pin')), '2580');
    await tester.enterText(find.byKey(const Key('age')), '54');
    await submitSignUp(tester);
    expect(find.text('इस नेटवर्क से बहुत से नए खाते बने हैं। थोड़ी देर बाद फिर कोशिश करें।'), findsOneWidget);
  });
}
