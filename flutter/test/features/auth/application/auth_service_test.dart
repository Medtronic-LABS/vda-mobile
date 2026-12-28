import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  group('phone number rule (auth.service.ts:198-202)', () {
    test('keeps the last 10 digits', () {
      expect(AuthService.normalizePhone('+91 98765 43210'), '9876543210');
    });

    test('rejects numbers that do not start with 6-9, in English like the PWA', () {
      expect(
        () => AuthService.normalizePhone('5876543210'),
        throwsA(
          isA<AppException>().having((e) => e.message, 'message', 'Please enter a valid 10-digit Indian mobile number'),
        ),
      );
    });
  });

  group('timeouts (api.ts:133-140)', () {
    test('match the PWA per endpoint', () {
      expect(ApiClient.timeoutFor('http://x/api/v1/sessions/s1/turns'), const Duration(seconds: 120));
      expect(ApiClient.timeoutFor('http://x/api/v1/voice/tts'), const Duration(seconds: 150));
      expect(ApiClient.timeoutFor('http://x/api/v1/voice/stt'), const Duration(seconds: 45));
      expect(ApiClient.timeoutFor('http://x/api/v1/sessions/s1/prescriptions'), const Duration(seconds: 90));
      expect(ApiClient.timeoutFor('http://x/api/v1/rx/uploads'), const Duration(seconds: 90));
      expect(ApiClient.timeoutFor('http://x/api/v1/rx/link'), const Duration(seconds: 20));
      expect(ApiClient.timeoutFor('http://x/api/v1/auth/login'), const Duration(seconds: 20));
    });
  });

  test('reads the backend nested error body (api.ts:264-282)', () {
    final error = ApiClient.apiError(
      ApiResponse(429, {
        'error': {'code': 'TOO_MANY_ATTEMPTS', 'message': 'Too many failed attempts. Try again later.'},
      }),
      'fallback',
    );
    expect(error.status, 429);
    expect(error.code, 'TOO_MANY_ATTEMPTS');
    expect(error.message, 'Too many failed attempts. Try again later.');
  });

  group('login', () {
    test('sends the normalised phone and PIN, saves the credentials and signs in', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      final user = await setup.service.login('98765 43210', '1234');

      expect(user.id, 'user-1');
      expect(setup.service.isAuthenticated, isTrue);
      expect(setup.adapter.requests.single.path, 'http://test/api/v1/auth/login');
      expect(setup.adapter.requests.single.data, {'phone': '9876543210', 'pin': '1234'});
      expect(setup.storage.saved?.accessToken, 'access-1');
      expect(setup.storage.saved?.refreshToken, 'refresh-1');
    });

    test('KNOWN ISSUE #2 copied: a nested 401 shows "Login failed with status 401"', () async {
      final setup = TestAuthSetup(
        (_) => jsonReply(401, {
          'error': {'code': 'INVALID_CREDENTIALS', 'message': 'Invalid mobile number or PIN.'},
        }),
      );
      expect(
        () => setup.service.login('9876543210', '0000'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'Login failed with status 401')),
      );
    });

    test('shows the offline message when the network is down', () async {
      final setup = TestAuthSetup(
        (request) => throw DioException.connectionError(requestOptions: request, reason: 'offline'),
      );
      expect(
        () => setup.service.login('9876543210', '1234'),
        throwsA(isA<VdaApiError>().having((e) => e.message, 'message', 'Connection unavailable. Please retry.')),
      );
    });
  });

  group('refresh rotation (auth.service.ts:261-321, copy exactly)', () {
    test('saves the next token BEFORE calling /auth/refresh and accepts the echoed token', () async {
      String? pendingAtCallTime;
      late TestAuthSetup setup;
      setup = TestAuthSetup((request) {
        if (request.path.endsWith('/auth/login')) return jsonReply(200, authJson());
        final body = request.data as Map;
        pendingAtCallTime = setup.storage.saved?.pendingRefreshToken;
        return jsonReply(200, authJson(token: 'access-2', refreshToken: body['nextRefreshToken'] as String));
      });
      await setup.service.login('9876543210', '1234');

      final renewed = await setup.service.renewSession();

      final refreshCall = setup.adapter.requests.last;
      final body = refreshCall.data as Map;
      expect(renewed, isTrue);
      expect(refreshCall.path, 'http://test/api/v1/auth/refresh');
      expect(body['refreshToken'], 'refresh-1');
      expect(body['nextRefreshToken'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$'))); // 32 bytes, base64url, no '='
      expect(pendingAtCallTime, body['nextRefreshToken']);
      expect(setup.storage.saved?.accessToken, 'access-2');
      expect(setup.storage.saved?.refreshToken, body['nextRefreshToken']);
      expect(setup.storage.saved?.pendingRefreshToken, isNull);
    });

    test('signs out when the server does not echo the next token', () async {
      final setup = TestAuthSetup((request) {
        if (request.path.endsWith('/auth/login')) return jsonReply(200, authJson());
        return jsonReply(200, authJson(token: 'access-2', refreshToken: 'something-else'));
      });
      await setup.service.login('9876543210', '1234');

      expect(await setup.service.renewSession(), isFalse);
      expect(setup.service.currentUser, isNull);
      expect(setup.storage.saved, isNull);
    });
  });

  group('restore at startup (auth.service.ts:36-79)', () {
    test('a valid saved login returns the profile', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, userJson()));
      setup.storage.saved = const StoredCredentials(accessToken: 'saved', refreshToken: 'r');

      final user = await setup.service.init();

      expect(user?.id, 'user-1');
      expect(setup.adapter.requests.single.headers['Authorization'], 'Bearer saved');
    });

    test('a 401 forgets the saved login', () async {
      final setup = TestAuthSetup(
        (_) => jsonReply(401, {
          'error': {'code': 'UNAUTHORIZED', 'message': 'Unauthorized'},
        }),
      );
      setup.storage.saved = const StoredCredentials(accessToken: 'saved'); // no refresh token → no renewal

      expect(await setup.service.init(), isNull);
      expect(setup.storage.saved, isNull);
    });

    test('offline keeps the saved login and reports the failure', () async {
      final setup = TestAuthSetup(
        (request) => throw DioException.connectionError(requestOptions: request, reason: 'offline'),
      );
      setup.storage.saved = const StoredCredentials(accessToken: 'saved', refreshToken: 'r');

      await expectLater(setup.service.init(), throwsA(isA<VdaApiError>()));
      expect(setup.storage.saved?.accessToken, 'saved');
    });
  });
  group('profile update (auth.service.ts:105-116, api.ts:381-398)', () {
    const update = ProfileUpdate(
      fullName: 'Ramesh Kumar',
      age: 46,
      gender: 'male',
      state: 'Haryana',
      district: 'Faridabad',
      language: 'en',
    );

    test('sends PUT /auth/profile with the PWA body, then reports the new profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/auth/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(), 'fullName': 'Ramesh Kumar', 'age': 46}),
      );
      await setup.service.login('9876543210', '1234');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      final updated = await setup.service.updateProfile(update);

      final request = setup.adapter.requests.last;
      expect(request.method, 'PUT');
      expect(request.path, 'http://test/api/v1/auth/profile');
      expect(request.headers['Authorization'], 'Bearer access-1');
      // No abhaNumber key when it is empty, like JSON.stringify drops undefined.
      expect(request.data, {
        'fullName': 'Ramesh Kumar',
        'age': 46,
        'gender': 'male',
        'state': 'Haryana',
        'district': 'Faridabad',
        'language': 'en',
      });
      expect(updated.fullName, 'Ramesh Kumar');
      expect(setup.service.currentUser?.age, 46);
      expect(reported, ['Ramesh Kumar']);
    });

    test('KNOWN ISSUE #2 copied: a nested error shows "Update profile failed with status 400"', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/auth/login')
            ? jsonReply(200, authJson())
            : jsonReply(400, {
                'error': {'code': 'VALIDATION_FAILED', 'message': 'fullName must not be empty'},
              }),
      );
      await setup.service.login('9876543210', '1234');
      expect(
        () => setup.service.updateProfile(update),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'Update profile failed with status 400')),
      );
    });

    test('needs a signed-in patient', () {
      final setup = TestAuthSetup((_) => jsonReply(200, {}));
      expect(
        () => setup.service.updateProfile(update),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'No authenticated user.')),
      );
      expect(setup.adapter.requests, isEmpty);
    });

    test('a reply that arrives after logout is dropped', () async {
      late final TestAuthSetup setup;
      setup = TestAuthSetup((request) {
        if (request.path.endsWith('/auth/profile')) {
          unawaited(setup.service.logout()); // the patient signs out while the save is on its way
          return jsonReply(200, {...userJson(), 'fullName': 'Late reply'});
        }
        return jsonReply(200, authJson());
      });
      await setup.service.login('9876543210', '1234');
      await expectLater(
        setup.service.updateProfile(update),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'AUTH_OPERATION_SUPERSEDED')),
      );
      await settle();
      expect(setup.service.currentUser, isNull);
    });
  });

  test(
    "logout removes this patient's saved chat session and prescription keys only (auth.service.ts:140-146)",
    () async {
      SharedPreferences.setMockInitialValues({
        'vda-active-session:user-1': 'session-1',
        'vda-prescription-status:user-1': '{}',
        'vda-prescription-notice:user-1': '{}',
        'vda-active-session:user-2': 'session-2',
        'vda-auto-voice': 'on',
      });
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await setup.service.login('9876543210', '1234');
      await setup.service.logout();

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getKeys(), {'vda-active-session:user-2', 'vda-auto-voice'});
      expect(setup.storage.saved, isNull);
    },
  );

  group('profile read again when the app comes back (auth.service.ts:118-127, App.tsx:750-762)', () {
    test('reads GET /auth/profile and reports the new profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/auth/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(), 'fullName': 'Ramesh Kumar', 'district': 'Palwal'}),
      );
      await setup.service.login('9876543210', '1234');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      final profile = await setup.service.refreshProfile();

      final request = setup.adapter.requests.last;
      expect(request.method, 'GET');
      expect(request.path, 'http://test/api/v1/auth/profile');
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect(profile?.fullName, 'Ramesh Kumar');
      expect(setup.service.currentUser?.district, 'Palwal');
      expect(reported, ['Ramesh Kumar']);
    });

    test('does nothing when no one is signed in', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, userJson()));
      expect(await setup.service.refreshProfile(), isNull);
      expect(setup.adapter.requests, isEmpty);
    });

    test('a reply for another patient is dropped', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/auth/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(id: 'user-2'), 'fullName': 'Someone Else'}),
      );
      await setup.service.login('9876543210', '1234');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      expect(await setup.service.refreshProfile(), isNull);
      expect(setup.service.currentUser?.fullName, 'Test Patient');
      expect(reported, isEmpty);
    });

    test('a reply that arrives after logout is dropped', () async {
      late final TestAuthSetup setup;
      setup = TestAuthSetup((request) {
        if (request.path.endsWith('/auth/profile')) {
          unawaited(setup.service.logout()); // the patient signs out while the read is on its way
          return jsonReply(200, {...userJson(), 'fullName': 'Late reply'});
        }
        return jsonReply(200, authJson());
      });
      await setup.service.login('9876543210', '1234');
      expect(await setup.service.refreshProfile(), isNull);
      await settle();
      expect(setup.service.currentUser, isNull);
    });

    test('a failure reaches the caller and keeps the profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/auth/login')
            ? jsonReply(200, authJson())
            : jsonReply(503, {
                'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'down'},
              }),
      );
      await setup.service.login('9876543210', '1234');
      await expectLater(setup.service.refreshProfile(), throwsA(isA<Exception>()));
      expect(setup.service.currentUser?.fullName, 'Test Patient');
      expect(setup.service.isAuthenticated, isTrue);
    });
  });

  group('medicine alarms when the patient changes (auth.service.ts:134, :164)', () {
    test("logout stops this patient's alarms before the session is revoked", () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await setup.service.login('9876543210', '1234');
      await setup.service.logout();
      expect(setup.suspendedAlarms, [('user-1', 1)], reason: 'after the login call, before the revoke call');
      expect(setup.adapter.requests, hasLength(2));
    });

    test("a different patient signing in stops the previous patient's alarms; the same patient does not", () async {
      var userId = 'user-1';
      final setup = TestAuthSetup((_) => jsonReply(200, authJson(userId: userId)));
      await setup.service.login('9876543210', '1234');
      await setup.service.login('9876543210', '1234');
      expect(setup.suspendedAlarms, isEmpty);
      userId = 'user-2';
      await setup.service.login('9123456789', '1234');
      expect(setup.suspendedAlarms.map((call) => call.$1), ['user-1']);
    });

    test('KNOWN ISSUE #55: after the server signs the patient out, their alarms are never stopped', () async {
      var userId = 'user-1';
      final setup = TestAuthSetup((_) => jsonReply(200, authJson(userId: userId)));
      await setup.service.login('9876543210', '1234');
      await setup.service.invalidateAuthentication();
      userId = 'user-2';
      await setup.service.login('9123456789', '1234');
      expect(setup.suspendedAlarms, isEmpty, reason: "user-1's alarms keep ringing for user-2");
    });
  });
}
