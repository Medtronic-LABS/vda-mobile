// Live check of the patient journey on the backend's patient API (`/api/v1/rx/patient/...`): sign-up with the
// profile, profile read and save, MPIN change and signing in with the new MPIN, a refused old MPIN, logout. It signs
// up a NEW made-up patient every run (phone 90000xxxxx, Faridabad) through the app's own code, so it works on an
// empty database too.
//
// Skipped unless a backend is given. Local backend only (rx module on: RX_ENABLED=true):
//   flutter test test/live/journey_live_test.dart --dart-define=LIVE_BACKEND=http://127.0.0.1:8000
// Never point it at the live server or use a real patient's details.
// ignore_for_file: avoid_print
@Tags(['live'])
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';

import '../helpers/test_fakes.dart';

const _backend = String.fromEnvironment('LIVE_BACKEND');

/// A random MPIN the server accepts (not all one digit, not a straight run).
String _randomMpin(Random random, int length) {
  while (true) {
    final mpin = List.generate(length, (_) => random.nextInt(10)).join();
    if (mpinProblem(mpin) == null) return mpin;
  }
}

void main() {
  test(
    'live: sign up with the profile, read and change it, change the MPIN, sign in again, logout',
    () async {
      final random = Random();
      final phone = '90000${List.generate(5, (_) => random.nextInt(10)).join()}';
      final mpin = _randomMpin(random, 4);
      final client = ApiClient(_backend);
      final storage = MemoryTokenStorage();
      final auth = AuthService(api: AuthApi(client), client: client, storage: storage);

      // 1. Sign-up (POST /rx/patient/signup)
      final user = await auth.signup(
        SignupRequest(
          phone: phone,
          mpin: mpin,
          fullName: 'Test Patient Journey',
          age: 52,
          gender: 'male',
          state: 'Haryana',
          district: 'Faridabad',
          language: 'hi',
        ),
      );
      expect(user.id, isNotEmpty);
      expect(user.district, 'Faridabad');
      expect(user.profileComplete, isTrue);
      print('SIGNUP ok: patient ${user.id}, ${user.district}, ${user.state}');

      // 2. The same number again is refused (409)
      await expectLater(
        auth.signup(
          SignupRequest(
            phone: phone,
            mpin: mpin,
            fullName: 'Test Patient Twice',
            age: 52,
            gender: 'male',
            state: 'Haryana',
            district: 'Faridabad',
            language: 'hi',
          ),
        ),
        throwsA(isA<AuthException>().having((e) => e.failure, 'failure', AuthFailure.alreadyRegistered)),
      );
      print('SIGNUP TWICE ok: refused as already registered');

      // 3. Sign in (POST /rx/patient/login) and read the profile (GET /rx/patient/me)
      await auth.login(phone, mpin);
      final profile = await auth.refreshProfile();
      expect(profile?.id, user.id);
      print('PROFILE READ ok: ${profile?.fullName}, age ${profile?.age}');

      // 4. Profile save (POST /rx/patient/profile), with an ABHA number, then without it
      final updated = await auth.updateProfile(
        const ProfileUpdate(
          fullName: 'Test Patient Journey Two',
          age: 53,
          gender: 'male',
          state: 'Haryana',
          district: 'Faridabad',
          language: 'en',
          abhaNumber: '12345678901234',
          setAbha: true,
        ),
      );
      expect(updated.fullName, 'Test Patient Journey Two');
      expect(updated.age, 53);
      expect(updated.language, 'en');
      expect(updated.abhaNumber, '12-3456-7890-1234');
      final cleared = await auth.updateProfile(const ProfileUpdate(setAbha: true));
      expect(cleared.abhaNumber, isNull);
      print('PROFILE SAVE ok: ${updated.fullName}, age ${updated.age}, ABHA saved then removed');

      // 5. Change the MPIN (POST /rx/patient/mpin): the app signs in again with the new one
      final newMpin = _randomMpin(random, 6);
      final before = storage.saved?.accessToken;
      await auth.changeMpin(mpin, newMpin);
      expect(auth.isAuthenticated, isTrue);
      expect(storage.saved?.accessToken, isNot(before));
      expect((await auth.refreshProfile())?.id, user.id);
      print('MPIN CHANGE ok: signed in again with the new 6-digit MPIN');

      // 6. Logout, then the old MPIN is refused and the new one works
      await auth.logout();
      expect(storage.saved, isNull);
      await expectLater(
        auth.login(phone, mpin),
        throwsA(isA<AuthException>().having((e) => e.failure, 'failure', AuthFailure.wrongNumberOrMpin)),
      );
      await auth.login(phone, newMpin);
      expect(auth.isAuthenticated, isTrue);
      await auth.logout();
      print('LOGOUT ok; old MPIN refused, new MPIN accepted');
    },
    skip: _backend.isEmpty ? 'Set LIVE_BACKEND to run against a local backend' : null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
