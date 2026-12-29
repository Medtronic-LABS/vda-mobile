import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/app.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_screen.dart';
import 'package:sehat_saathi/features/auth/presentation/complete_profile_screen.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/shell/presentation/app_shell.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_fakes.dart';

/// The first screen after start: the sign-in screen, the one-time profile form, or the app.
void main() {
  late TestAuthSetup setup;
  final profileSaves = <Object?>[];

  Map<String, dynamic> oldAccount() => {
    ...userJson(id: 3, profileComplete: false),
    'age': null,
    'gender': null,
    'state': null,
    'district': null,
    'language': null,
  };

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(setup.client),
          authServiceProvider.overrideWithValue(setup.service),
          chimePlayerProvider.overrideWithValue(RecordingChimePlayer()),
          languageProvider.overrideWith(() => FixedLanguageController('hi')),
          facilitiesApiProvider.overrideWithValue(FakeFacilitiesApi()),
          deviceLocationProvider.overrideWithValue(FakeDeviceLocation()),
          directionsApiProvider.overrideWithValue(FakeDirectionsApi()),
          voiceRecorderProvider.overrideWithValue(FakeVoiceRecorder()),
          rxStatusControllerProvider.overrideWith(FixedRxStatusController.new),
        ],
        child: const SehatSaathiApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileSaves.clear();
  });

  testWidgets('no saved sign-in: the sign-in screen', (tester) async {
    setup = TestAuthSetup((_) => jsonReply(404, {'detail': 'Not found'}));
    await pumpApp(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
  });

  testWidgets('an account made before profiles: the profile form first, then the app', (tester) async {
    setup = TestAuthSetup((request) {
      if (request.path.endsWith('/rx/patient/me')) return jsonReply(200, oldAccount());
      if (request.path.endsWith('/rx/patient/profile')) {
        profileSaves.add(request.data);
        return jsonReply(200, userJson(id: 3));
      }
      return jsonReply(404, {'detail': 'Not found'});
    });
    setup.storage.saved = const StoredCredentials(accessToken: 'saved');
    await pumpApp(tester);

    expect(find.byType(CompleteProfileScreen), findsOneWidget);
    expect(find.text('अपनी जानकारी पूरी करें'), findsOneWidget);
    expect(find.byKey(const Key('edit-profile-cancel')), findsNothing, reason: 'no way around it but signing out');
    expect(find.byType(AppShell), findsNothing);

    await tester.enterText(find.byKey(const Key('edit-age')), '61');
    await tester.ensureVisible(find.byKey(const Key('edit-profile-save')));
    await tester.tap(find.byKey(const Key('edit-profile-save')));
    await tester.pumpAndSettle();

    expect(profileSaves.single, {
      'name': 'Test Patient',
      'age': 61,
      'gender': 'male',
      'state': 'Haryana',
      'district': 'Faridabad',
      'language': 'hi',
      'abha_number': null,
    });
    expect(find.byType(CompleteProfileScreen), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('the profile form can sign out instead', (tester) async {
    setup = TestAuthSetup(
      (request) => request.path.endsWith('/rx/patient/me')
          ? jsonReply(200, oldAccount())
          : jsonReply(404, {'detail': 'Not found'}),
    );
    setup.storage.saved = const StoredCredentials(accessToken: 'saved');
    await pumpApp(tester);

    await tester.ensureVisible(find.byKey(const Key('complete-profile-sign-out')));
    await tester.tap(find.byKey(const Key('complete-profile-sign-out')));
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(setup.storage.saved, isNull);
  });
}
