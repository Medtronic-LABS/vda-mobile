import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/test_fakes.dart';

/// Made-up test numbers only (90000xxxxx).
const _phone = '9000000001';

Matcher _fails(AuthFailure failure) => throwsA(isA<AuthException>().having((e) => e.failure, 'failure', failure));

void main() {
  group('rules checked before sending (rx/auth.py, rx/profile.py)', () {
    test('phone: the last 10 digits, starting 6-9', () {
      expect(cleanPhone('+91 90000 00001'), _phone);
      expect(cleanPhone('9000000001'), _phone);
      expect(cleanPhone('5000000001'), isNull);
      expect(cleanPhone('90000'), isNull);
    });

    test('MPIN: 4 or 6 digits, not all the same digit and not a straight run', () {
      for (final good in ['2580', '1357', '9012', '385920', '112233']) {
        expect(mpinProblem(good), isNull, reason: good);
      }
      for (final length in ['', '123', '12345', '1234567', '12a4']) {
        expect(mpinProblem(length), AuthFailure.mpinLength, reason: length);
      }
      for (final weak in ['1111', '1234', '4321', '0123', '123456', '654321', '000000']) {
        expect(mpinProblem(weak), AuthFailure.mpinWeak, reason: weak);
      }
    });

    test('ABHA: empty, or 14 digits with spaces or dashes', () {
      expect(cleanAbha(''), '');
      expect(cleanAbha('  '), '');
      expect(cleanAbha('12-3456-7890-1234'), '12345678901234');
      expect(cleanAbha('12 3456 7890 1234'), '12345678901234');
      expect(cleanAbha('12-3456'), isNull);
    });

    test("the server's refusals become the app's own failures", () {
      expect(
        authFailureFor(401, {'detail': 'Wrong mobile number or MPIN'}, signIn: true),
        AuthFailure.wrongNumberOrMpin,
      );
      expect(authFailureFor(401, {'detail': 'Please sign in again'}), AuthFailure.signInAgain);
      expect(authFailureFor(423, {'detail': 'Too many wrong MPINs: try again in 15 minutes'}), AuthFailure.locked);
      expect(authFailureFor(429, {'detail': 'Too many new accounts'}, signIn: true), AuthFailure.tooManyTries);
      expect(authFailureFor(409, {'detail': 'already registered'}, signIn: true), AuthFailure.alreadyRegistered);
      expect(authFailureFor(400, {'detail': 'Choose an MPIN that is harder to guess'}), AuthFailure.mpinWeak);
      expect(authFailureFor(400, {'detail': 'The current MPIN is wrong'}), AuthFailure.currentMpinWrong);
      expect(authFailureFor(400, {'detail': 'Enter your age (1 to 120)'}), AuthFailure.age);
      expect(authFailureFor(400, {'detail': 'Something new'}), AuthFailure.invalid);
      expect(
        authFailureFor(422, {
          'detail': [
            {
              'loc': ['body', 'name'],
              'msg': 'too short',
            },
          ],
        }),
        AuthFailure.invalid,
      );
      expect(authFailureFor(404, {'detail': 'Not found'}), AuthFailure.unavailable);
      expect(authFailureFor(503, null), AuthFailure.unavailable);
    });
  });

  group('timeouts', () {
    test('per endpoint', () {
      expect(ApiClient.timeoutFor('http://x/api/v1/sessions/s1/turns'), const Duration(seconds: 120));
      expect(ApiClient.timeoutFor('http://x/api/v1/voice/tts'), const Duration(seconds: 150));
      expect(ApiClient.timeoutFor('http://x/api/v1/voice/stt'), const Duration(seconds: 45));
      expect(ApiClient.timeoutFor('http://x/api/v1/rx/uploads'), const Duration(seconds: 90));
      expect(ApiClient.timeoutFor('http://x/api/v1/rx/patient/login'), const Duration(seconds: 20));
    });
  });

  group('sign in (POST /rx/patient/login)', () {
    test('sends the cleaned number and the MPIN, saves the token and signs in', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson(userId: 7)));
      final user = await setup.service.login('+91 90000 00001', '2580');

      expect(user.id, '7', reason: 'the server id is a number; the app keeps it as text');
      expect(user.fullName, 'Test Patient');
      expect(setup.service.isAuthenticated, isTrue);
      final request = setup.adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, 'http://test/api/v1/rx/patient/login');
      expect(request.data, {'phone': _phone, 'mpin': '2580'});
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(setup.storage.saved?.accessToken, 'access-1');
      expect(setup.storage.saved?.toJson(), {'accessToken': 'access-1'}, reason: 'the token only');
    });

    test('a wrong number or MPIN, a lock and a busy network each have their own failure', () async {
      for (final (status, failure) in [
        (401, AuthFailure.wrongNumberOrMpin),
        (423, AuthFailure.locked),
        (429, AuthFailure.tooManyTries),
        (500, AuthFailure.unavailable),
      ]) {
        final setup = TestAuthSetup((_) => jsonReply(status, {'detail': 'server text'}));
        await expectLater(setup.service.login(_phone, '2580'), _fails(failure), reason: '$status');
        expect(setup.service.isAuthenticated, isFalse);
        expect(setup.storage.saved, isNull);
      }
    });

    test('a wrong 401 at sign-in does not count as an expired sign-in', () async {
      final setup = TestAuthSetup((_) => jsonReply(401, {'detail': 'Wrong mobile number or MPIN'}));
      final reported = <UserProfile?>[];
      setup.service.subscribe(reported.add);
      await expectLater(setup.service.login(_phone, '2580'), _fails(AuthFailure.wrongNumberOrMpin));
      expect(reported, isEmpty);
    });

    test('offline: the network failure', () async {
      final setup = TestAuthSetup(
        (request) => throw DioException.connectionError(requestOptions: request, reason: 'offline'),
      );
      await expectLater(setup.service.login(_phone, '2580'), _fails(AuthFailure.network));
    });

    test('a number that cannot be a mobile number is refused before sending', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await expectLater(setup.service.login('12345', '2580'), _fails(AuthFailure.phone));
      expect(setup.adapter.requests, isEmpty);
    });

    test('an answer the app cannot read is "unavailable", never a sign-in', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, {'token': 'x'}));
      await expectLater(setup.service.login(_phone, '2580'), _fails(AuthFailure.unavailable));
      expect(setup.service.isAuthenticated, isFalse);
    });
  });

  group('sign up (POST /rx/patient/signup)', () {
    const request = SignupRequest(
      phone: '+91 90000 00001',
      mpin: '2580',
      fullName: 'Lakshmi Devi',
      age: 54,
      gender: 'female',
      state: 'Haryana',
      district: 'Faridabad',
      language: 'hi',
    );

    test('sends the server field names, without an empty ABHA number, and signs in', () async {
      final setup = TestAuthSetup((_) => jsonReply(201, authJson(userId: 7)));
      final user = await setup.service.signup(request);

      expect(user.id, '7');
      final sent = setup.adapter.requests.single;
      expect(sent.path, 'http://test/api/v1/rx/patient/signup');
      expect(sent.data, {
        'phone': _phone,
        'name': 'Lakshmi Devi',
        'mpin': '2580',
        'age': 54,
        'gender': 'female',
        'state': 'Haryana',
        'district': 'Faridabad',
        'language': 'hi',
      });
      expect(setup.storage.saved?.accessToken, 'access-1');
    });

    test('an ABHA number is sent as abha_number', () {
      final json = SignupRequest(
        phone: _phone,
        mpin: '2580',
        fullName: 'Lakshmi Devi',
        age: 54,
        gender: 'female',
        state: 'Haryana',
        district: 'Faridabad',
        language: 'en',
        abhaNumber: '12345678901234',
      ).toJson();
      expect(json['abha_number'], '12345678901234');
    });

    test('a number already registered, and too many sign-ups from the network', () async {
      for (final (status, failure) in [(409, AuthFailure.alreadyRegistered), (429, AuthFailure.tooManyTries)]) {
        final setup = TestAuthSetup((_) => jsonReply(status, {'detail': 'server text'}));
        await expectLater(setup.service.signup(request), _fails(failure));
        expect(setup.service.isAuthenticated, isFalse);
      }
    });
  });

  group('the patient from the server', () {
    test('an account made before profiles asks for the profile', () {
      final user = UserProfile.fromJson({
        'id': 3,
        'name': 'Old Account',
        'phone': _phone,
        'age': null,
        'gender': null,
        'state': null,
        'district': null,
        'language': null,
        'abha_number': null,
        'profile_complete': false,
      });
      expect(user.profileComplete, isFalse);
      expect(user.age, 0);
      expect(user.gender, '');
      expect(user.language, 'hi');
    });

    test('a missing flag never blocks the patient', () {
      expect(UserProfile.fromJson({'id': 1, 'name': 'A B'}).profileComplete, isTrue);
    });
  });

  group('restore at startup (GET /rx/patient/me)', () {
    test('a valid saved sign-in returns the profile', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, userJson()));
      setup.storage.saved = const StoredCredentials(accessToken: 'saved');

      final user = await setup.service.init();

      expect(user?.id, 'user-1');
      final request = setup.adapter.requests.single;
      expect(request.path, 'http://test/api/v1/rx/patient/me');
      expect(request.headers['Authorization'], 'Bearer saved');
    });

    test(
      'a 401 forgets the saved sign-in (expired, MPIN reset, account turned off, or an older app sign-in)',
      () async {
        final setup = TestAuthSetup((_) => jsonReply(401, {'detail': 'Please sign in again'}));
        setup.storage.saved = const StoredCredentials(accessToken: 'saved');

        expect(await setup.service.init(), isNull);
        expect(setup.storage.saved, isNull);
      },
    );

    test('offline keeps the saved sign-in and reports the failure', () async {
      final setup = TestAuthSetup(
        (request) => throw DioException.connectionError(requestOptions: request, reason: 'offline'),
      );
      setup.storage.saved = const StoredCredentials(accessToken: 'saved');

      await expectLater(setup.service.init(), _fails(AuthFailure.network));
      expect(setup.storage.saved?.accessToken, 'saved');
    });

    test('a server error keeps the saved sign-in', () async {
      final setup = TestAuthSetup((_) => jsonReply(503, {'detail': 'down'}));
      setup.storage.saved = const StoredCredentials(accessToken: 'saved');

      await expectLater(setup.service.init(), _fails(AuthFailure.unavailable));
      expect(setup.storage.saved?.accessToken, 'saved');
    });
  });

  group('a 401 on any signed-in call signs the patient out', () {
    test('the next call after the token expired: back to the sign-in screen', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/login')
            ? jsonReply(200, authJson())
            : jsonReply(401, {'detail': 'Please sign in again'}),
      );
      await setup.service.login(_phone, '2580');
      final reported = <UserProfile?>[];
      setup.service.subscribe(reported.add);

      final response = await setup.client.send(
        'GET',
        'http://test/api/v1/rx/patient/today',
        headers: setup.client.jsonHeaders(),
      );
      await settle();

      expect(response.status, 401);
      expect(setup.service.isAuthenticated, isFalse);
      expect(setup.storage.saved, isNull);
      expect(reported, [null]);
    });

    test("a late 401 for an earlier sign-in's token changes nothing", () async {
      final late401 = Completer<void>();
      var logins = 0;
      final setup = TestAuthSetup((request) async {
        if (request.path.endsWith('/login')) return jsonReply(200, authJson(token: 'token-${++logins}'));
        await late401.future; // answered only after the patient signed in again
        return jsonReply(401, {'detail': 'Please sign in again'});
      });
      await setup.service.login(_phone, '2580'); // token-1
      final call = setup.client.send('GET', 'http://test/api/v1/rx/patient/today', headers: setup.client.jsonHeaders());
      await settle();
      await setup.service.login(_phone, '2580'); // token-2
      late401.complete();
      expect((await call).status, 401);
      await settle();
      expect(setup.service.isAuthenticated, isTrue);
      expect(setup.client.authToken, 'token-2');
    });

    test('a call made with an earlier sign-in is refused before it is sent', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await setup.service.login(_phone, '2580');
      final oldHeaders = {...setup.client.jsonHeaders(), 'Authorization': 'Bearer old'};
      await expectLater(
        setup.client.send('GET', 'http://test/api/v1/rx/patient/today', headers: oldHeaders),
        throwsA(anything),
      );
      expect(setup.adapter.requests, hasLength(1));
    });
  });

  group('profile change (POST /rx/patient/profile)', () {
    const update = ProfileUpdate(
      fullName: 'Ramesh Kumar',
      age: 46,
      gender: 'male',
      state: 'Haryana',
      district: 'Palwal',
      language: 'en',
      setAbha: true,
    );

    test('sends only the fields given, an emptied ABHA as null, then reports the new profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(), 'name': 'Ramesh Kumar', 'age': 46, 'district': 'Palwal'}),
      );
      await setup.service.login(_phone, '2580');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      final updated = await setup.service.updateProfile(update);

      final request = setup.adapter.requests.last;
      expect(request.method, 'POST');
      expect(request.path, 'http://test/api/v1/rx/patient/profile');
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect(request.data, {
        'name': 'Ramesh Kumar',
        'age': 46,
        'gender': 'male',
        'state': 'Haryana',
        'district': 'Palwal',
        'language': 'en',
        'abha_number': null,
      });
      expect(updated.fullName, 'Ramesh Kumar');
      expect(setup.service.currentUser?.district, 'Palwal');
      expect(reported, ['Ramesh Kumar']);
    });

    test('the language alone', () {
      expect(const ProfileUpdate.language('en').toJson(), {'language': 'en'});
    });

    test("a refused field becomes that field's failure", () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/login')
            ? jsonReply(200, authJson())
            : jsonReply(400, {'detail': 'The ABHA number has 14 digits'}),
      );
      await setup.service.login(_phone, '2580');
      await expectLater(setup.service.updateProfile(update), _fails(AuthFailure.abha));
      expect(setup.service.currentUser?.fullName, 'Test Patient');
    });

    test('needs a signed-in patient', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, {}));
      await expectLater(setup.service.updateProfile(update), _fails(AuthFailure.signInAgain));
      expect(setup.adapter.requests, isEmpty);
    });

    test('a reply that arrives after logout is dropped', () async {
      late final TestAuthSetup setup;
      setup = TestAuthSetup((request) {
        if (request.path.endsWith('/profile')) {
          unawaited(setup.service.logout()); // the patient signs out while the save is on its way
          return jsonReply(200, {...userJson(), 'name': 'Late reply'});
        }
        return jsonReply(200, authJson());
      });
      await setup.service.login(_phone, '2580');
      await expectLater(setup.service.updateProfile(update), _fails(AuthFailure.signInAgain));
      await settle();
      expect(setup.service.currentUser, isNull);
    });
  });

  group('change MPIN (POST /rx/patient/mpin)', () {
    test('changes it, then signs in again with the new MPIN (the server signed every phone out)', () async {
      var logins = 0;
      final setup = TestAuthSetup((request) {
        if (request.path.endsWith('/mpin')) return jsonReply(200, {'ok': true});
        final second = ++logins > 1;
        return jsonReply(200, authJson(token: second ? 'access-2' : 'access-1'));
      });
      await setup.service.login(_phone, '2580');

      await setup.service.changeMpin('2580', '385920');

      final paths = [for (final r in setup.adapter.requests) r.path.split('/api/v1').last];
      expect(paths, ['/rx/patient/login', '/rx/patient/mpin', '/rx/patient/login']);
      expect(setup.adapter.requests[1].data, {'current': '2580', 'new': '385920'});
      expect(setup.adapter.requests[1].headers['Authorization'], 'Bearer access-1');
      expect(setup.adapter.requests[2].data, {'phone': _phone, 'mpin': '385920'});
      expect(setup.service.isAuthenticated, isTrue);
      expect(setup.storage.saved?.accessToken, 'access-2');
      expect(setup.client.authToken, 'access-2');
    });

    test('a wrong current MPIN changes nothing', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/mpin')
            ? jsonReply(400, {'detail': 'The current MPIN is wrong'})
            : jsonReply(200, authJson()),
      );
      await setup.service.login(_phone, '2580');
      await expectLater(setup.service.changeMpin('0000', '385920'), _fails(AuthFailure.currentMpinWrong));
      expect(setup.service.isAuthenticated, isTrue);
      expect(setup.adapter.requests, hasLength(2));
    });

    test('a weak new MPIN is refused before sending', () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await setup.service.login(_phone, '2580');
      await expectLater(setup.service.changeMpin('2580', '1234'), _fails(AuthFailure.mpinWeak));
      expect(setup.adapter.requests, hasLength(1));
    });

    test('if signing in again fails, the patient is signed out to sign in with the new MPIN', () async {
      var logins = 0;
      final setup = TestAuthSetup((request) {
        if (request.path.endsWith('/mpin')) return jsonReply(200, {'ok': true});
        final second = ++logins > 1;
        if (second) throw DioException.connectionError(requestOptions: request, reason: 'offline');
        return jsonReply(200, authJson());
      });
      await setup.service.login(_phone, '2580');
      await setup.service.changeMpin('2580', '385920');
      expect(setup.service.isAuthenticated, isFalse);
      expect(setup.storage.saved, isNull);
    });

    test('a 401 for another call while the MPIN changes does not sign the patient out', () async {
      var logins = 0;
      late final TestAuthSetup setup;
      setup = TestAuthSetup((request) {
        if (request.path.endsWith('/mpin')) {
          // Another screen's call with the old token, refused because the MPIN just changed.
          unawaited(
            setup.client.send('GET', 'http://test/api/v1/rx/patient/today', headers: setup.client.jsonHeaders()),
          );
          return jsonReply(200, {'ok': true});
        }
        if (request.path.endsWith('/today')) return jsonReply(401, {'detail': 'Please sign in again'});
        final second = ++logins > 1;
        return jsonReply(200, authJson(token: second ? 'access-2' : 'access-1'));
      });
      await setup.service.login(_phone, '2580');
      await setup.service.changeMpin('2580', '385920');
      await settle();
      expect(setup.service.isAuthenticated, isTrue);
      expect(setup.client.authToken, 'access-2');
    });
  });

  test("logout forgets the token and removes this patient's cached chat session and prescription keys", () async {
    SharedPreferences.setMockInitialValues({
      'vda-active-session:user-1': 'session-1',
      'vda-prescription-status:user-1': '{}',
      'vda-prescription-notice:user-1': '{}',
      'vda-active-session:user-2': 'session-2',
      'vda-auto-voice': 'on',
    });
    final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
    await setup.service.login(_phone, '2580');
    await setup.service.logout();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), {'vda-active-session:user-2', 'vda-auto-voice'});
    expect(setup.storage.saved, isNull);
    expect(setup.client.authToken, isNull);
    expect(setup.adapter.requests, hasLength(1), reason: 'the token is not stored on the server: no call');
  });

  group('profile read again when the app comes back (GET /rx/patient/me)', () {
    test('reports the new profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(), 'name': 'Ramesh Kumar', 'district': 'Palwal'}),
      );
      await setup.service.login(_phone, '2580');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      final profile = await setup.service.refreshProfile();

      final request = setup.adapter.requests.last;
      expect(request.method, 'GET');
      expect(request.path, 'http://test/api/v1/rx/patient/me');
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
        (request) => request.path.endsWith('/login')
            ? jsonReply(200, authJson())
            : jsonReply(200, {...userJson(id: 'user-2'), 'name': 'Someone Else'}),
      );
      await setup.service.login(_phone, '2580');
      final reported = <String?>[];
      setup.service.subscribe((user) => reported.add(user?.fullName));

      expect(await setup.service.refreshProfile(), isNull);
      expect(setup.service.currentUser?.fullName, 'Test Patient');
      expect(reported, isEmpty);
    });

    test('a failure reaches the caller and keeps the profile', () async {
      final setup = TestAuthSetup(
        (request) => request.path.endsWith('/login') ? jsonReply(200, authJson()) : jsonReply(503, {'detail': 'down'}),
      );
      await setup.service.login(_phone, '2580');
      await expectLater(setup.service.refreshProfile(), throwsA(isA<AuthException>()));
      expect(setup.service.currentUser?.fullName, 'Test Patient');
      expect(setup.service.isAuthenticated, isTrue);
    });
  });

  group('medicine alarms when the patient changes (auth.service.ts:134, :164)', () {
    test("logout stops this patient's alarms first", () async {
      final setup = TestAuthSetup((_) => jsonReply(200, authJson()));
      await setup.service.login(_phone, '2580');
      await setup.service.logout();
      expect(setup.suspendedAlarms, [('user-1', 1)]);
    });

    test("a different patient signing in stops the previous patient's alarms; the same patient does not", () async {
      var userId = 'user-1';
      final setup = TestAuthSetup((_) => jsonReply(200, authJson(userId: userId)));
      await setup.service.login(_phone, '2580');
      await setup.service.login(_phone, '2580');
      expect(setup.suspendedAlarms, isEmpty);
      userId = 'user-2';
      await setup.service.login('9000000002', '2580');
      expect(setup.suspendedAlarms.map((call) => call.$1), ['user-1']);
    });
  });
}
