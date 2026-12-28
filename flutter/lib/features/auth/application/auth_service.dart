import 'dart:async';

import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/storage/patient_cache.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/data/token_storage.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';

typedef AuthListener = void Function(UserProfile? user);

/// Owns the patient's sign-in: mobile number + MPIN, one 30-day token (the backend's patient sign-in,
/// `/api/v1/rx/patient/...`).
///
/// - Startup: read the saved token; check it with `GET /rx/patient/me`. 401 → forget it; offline, timeout or
///   server error → keep it and let the patient retry.
/// - Sign-in and sign-up save the token encrypted, then mark the patient as signed in.
/// - Any 401 on a signed-in call (expired, MPIN changed or reset, account turned off) signs the patient out: the
///   app shows the sign-in screen. There is no token renewal.
/// - An "epoch" number stops an older, slower operation from overwriting a newer one.
class AuthService {
  AuthService({
    required this._api,
    required this._client,
    required this._storage,
    PatientCache? patientCache,
    this._suspendReminderAlarms,
  }) : _patientCache = patientCache ?? const PatientCache() {
    _client.setUnauthorizedHandler(_onUnauthorized);
  }

  final AuthApi _api;
  final ApiClient _client;
  final TokenStorage _storage;
  final PatientCache _patientCache;

  /// Cancels a patient's waiting medicine alarms (`medicineReminderService.suspendNotifications`).
  final Future<void> Function(String patientId)? _suspendReminderAlarms;

  UserProfile? _currentUser;
  String? _token;
  final Set<AuthListener> _listeners = {};
  bool _initialized = false;
  Future<UserProfile?>? _initialization;
  int _authEpoch = 0;
  Future<void> _persistenceQueue = Future.value();
  bool _sessionPersisted = true;

  /// True while the MPIN is being changed: the server has already refused the old token, and the app is signing
  /// in again with the new MPIN, so a 401 for another call in that moment must not sign the patient out.
  bool _changingMpin = false;

  UserProfile? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null && _token != null;

  /// False when the sign-in could only be kept in memory (secure storage failed).
  bool get isSessionPersisted => _sessionPersisted;

  /// Returns a function that removes the listener.
  void Function() subscribe(AuthListener listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  Future<UserProfile?> init() {
    if (_initialized) return Future.value(_currentUser);
    return _initialization ??= _restoreAuthenticatedSession();
  }

  Future<UserProfile?> _restoreAuthenticatedSession() async {
    final epoch = _authEpoch;
    var completed = false;
    try {
      final credentials = await _storage.getCredentials();
      if (epoch != _authEpoch) return _currentUser;
      if (credentials == null) {
        completed = true;
        return null;
      }
      _token = credentials.accessToken;
      _client.setAuthToken(credentials.accessToken);
      final profile = await _api.getProfile();
      if (epoch != _authEpoch) return _currentUser;
      _currentUser = profile;
      _sessionPersisted = true;
      completed = true;
      return profile;
    } catch (error) {
      if (epoch != _authEpoch) return _currentUser;
      if (error is AuthException && error.failure == AuthFailure.signInAgain) {
        await _clearAuthentication();
        completed = true;
        return null;
      }
      // A timeout, offline phone or server failure does not prove the saved sign-in is bad. Keep it.
      rethrow;
    } finally {
      if (epoch == _authEpoch) {
        _initialized = completed;
        _initialization = null;
        if (completed) _notify();
      }
    }
  }

  /// Creates the account. Throws [AuthException] (for example [AuthFailure.alreadyRegistered]).
  Future<UserProfile> signup(SignupRequest request) async {
    final phone = cleanPhone(request.phone);
    if (phone == null) throw const AuthException(AuthFailure.phone);
    final epoch = ++_authEpoch;
    final response = await _api.signup(request.copyWith(phone: phone));
    await _acceptAuthentication(response, epoch);
    return response.user;
  }

  /// Signs in. Throws [AuthException] (for example [AuthFailure.wrongNumberOrMpin] or [AuthFailure.locked]).
  Future<UserProfile> login(String phone, String mpin) async {
    final number = cleanPhone(phone);
    if (number == null) throw const AuthException(AuthFailure.phone);
    final epoch = ++_authEpoch;
    final response = await _api.login(number, mpin);
    await _acceptAuthentication(response, epoch);
    return response.user;
  }

  /// Saves profile changes. A reply that arrives after the patient signed out or switched account is dropped, so it
  /// can never overwrite the newer sign-in.
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    final user = _currentUser;
    if (user == null || _token == null) throw const AuthException(AuthFailure.signInAgain);
    final epoch = _authEpoch;
    final updated = await _api.updateProfile(update);
    if (epoch != _authEpoch || _currentUser?.id != user.id || updated.id != user.id) {
      throw const AuthException(AuthFailure.signInAgain);
    }
    _currentUser = updated;
    _notify();
    return updated;
  }

  /// Reads the patient's profile again from the server; the app does this each time it comes back to the front.
  /// Returns null, changing nothing, when no one is signed in, or when the reply comes after a sign-out or account
  /// switch or is for another patient. Errors reach the caller.
  Future<UserProfile?> refreshProfile() async {
    final user = _currentUser;
    if (user == null || _token == null) return null;
    final epoch = _authEpoch;
    final profile = await _api.getProfile();
    if (epoch != _authEpoch || _currentUser?.id != user.id || profile.id != user.id) return null;
    _currentUser = profile;
    _notify();
    return profile;
  }

  /// Changes the MPIN, then signs in again with it: the server signs the patient out everywhere when the MPIN
  /// changes, this phone included. Throws [AuthException] when the MPIN was not changed (for example
  /// [AuthFailure.currentMpinWrong]). If it changed but signing in again fails, the patient is taken to the sign-in
  /// screen to sign in with the new MPIN.
  Future<void> changeMpin(String current, String next) async {
    final user = _currentUser;
    if (user == null || _token == null) throw const AuthException(AuthFailure.signInAgain);
    final problem = mpinProblem(next);
    if (problem != null) throw AuthException(problem);
    final epoch = _authEpoch;
    _changingMpin = true;
    try {
      await _api.changeMpin(current, next);
      if (epoch != _authEpoch || _currentUser?.id != user.id) return;
      final AuthResponse response;
      try {
        response = await _api.login(user.phone, next);
      } catch (_) {
        if (epoch == _authEpoch) await invalidateAuthentication();
        return;
      }
      if (epoch != _authEpoch) return;
      await _acceptAuthentication(response, ++_authEpoch);
    } finally {
      _changingMpin = false;
    }
  }

  Future<void> logout() async {
    final epoch = ++_authEpoch;
    final userId = _currentUser?.id;
    // This patient's alarms stop first. A failure here stops the sign-out, as in the PWA (auth.service.ts:134).
    if (userId != null) await _suspendReminderAlarms?.call(userId);
    // The token is not stored on the server, so signing out needs no call: it is forgotten on the phone.
    await _clearAuthentication(epoch);
    _initialized = true;
    _notify();
    // The saved chat session and prescription keys are a cache, not a credential (auth.service.ts:140-146).
    if (userId != null) await _patientCache.clear(userId);
  }

  /// Forgets the sign-in without calling the server (the server refused the token).
  /// KNOWN ISSUE #55 (copied): the patient's medicine alarms are not cancelled, and as no patient is signed in
  /// afterwards, the next sign-in on this phone does not cancel them either.
  Future<void> invalidateAuthentication() async {
    final epoch = ++_authEpoch;
    await _clearAuthentication(epoch);
    _initialized = true;
    _notify();
  }

  /// A signed-in call was refused with 401: sign out, unless no one is signed in yet (the start-up check handles
  /// its own answer) or the MPIN is being changed.
  void _onUnauthorized() {
    if (_currentUser == null || _changingMpin) return;
    unawaited(invalidateAuthentication().then<void>((_) {}, onError: (Object _) {}));
  }

  Future<void> _acceptAuthentication(AuthResponse response, int epoch) async {
    if (epoch != _authEpoch) throw const AuthException(AuthFailure.signInAgain);
    final user = response.user;
    final previousUserId = _currentUser?.id;
    if (previousUserId != null && previousUserId != user.id) {
      // The previous patient's alarms stop and their cache goes (auth.service.ts:164-168).
      await _suspendReminderAlarms?.call(previousUserId);
      await _patientCache.clear(previousUserId);
    }
    if (epoch != _authEpoch) throw const AuthException(AuthFailure.signInAgain);
    var persisted = false;
    try {
      persisted = await _commitPersistedToken(epoch, StoredCredentials(accessToken: response.token));
    } catch (_) {
      // The account is already signed in on the server. Keep it in memory only; never save it unencrypted.
      await _commitPersistedToken(epoch, null);
    }
    if (epoch != _authEpoch) throw const AuthException(AuthFailure.signInAgain);
    _currentUser = user;
    _token = response.token;
    _sessionPersisted = persisted;
    _initialized = true;
    _client.setAuthToken(response.token);
    _initialization = null;
    _notify();
  }

  Future<void> _clearAuthentication([int? epoch]) async {
    final operationEpoch = epoch ?? _authEpoch;
    final cleared = await _commitPersistedToken(operationEpoch, null);
    if (!cleared || operationEpoch != _authEpoch) throw const AuthException(AuthFailure.signInAgain);
    _currentUser = null;
    _token = null;
    _client.clearAuthToken();
    _sessionPersisted = true;
  }

  /// Saves (or removes) credentials one at a time, in order. Returns false if a newer operation won.
  Future<bool> _commitPersistedToken(int epoch, StoredCredentials? credentials) async {
    var committed = false;
    final write = _persistenceQueue.then((_) async {
      if (epoch != _authEpoch) return;
      if (credentials != null) {
        await _storage.setCredentials(credentials);
      } else {
        await _storage.remove();
      }
      if (epoch != _authEpoch) return;
      committed = true;
    });
    _persistenceQueue = write.then((_) {}, onError: (_) {});
    await write;
    return committed;
  }

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener(_currentUser);
    }
  }
}
