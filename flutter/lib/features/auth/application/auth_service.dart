import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/core/storage/patient_cache.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/data/token_storage.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

typedef AuthListener = void Function(UserProfile? user);

/// Owns the patient's login (PWA `AuthService`, vda-mobile/src/services/auth.service.ts).
///
/// - Startup: read the saved login; check it with GET /auth/profile.
///   401/403 → forget it; offline, timeout or server error → keep it and let the patient retry.
/// - Login and sign-up save the credentials encrypted, then mark the patient as signed in.
/// - Refresh rotation (copy exactly, lines 261-321): the app creates the next refresh token,
///   saves it BEFORE calling /auth/refresh, and the server must echo it back.
/// - An "epoch" number stops an older, slower operation from overwriting a newer one.
class AuthService {
  AuthService({
    required this._api,
    required this._client,
    required this._storage,
    PatientCache? patientCache,
    Random? random,
    this._suspendReminderAlarms,
  }) : _patientCache = patientCache ?? const PatientCache(),
       _random = random ?? Random.secure() {
    _client.setRefreshHandler(renewSession);
  }

  final AuthApi _api;
  final ApiClient _client;
  final TokenStorage _storage;
  final PatientCache _patientCache;
  final Random _random;

  /// Cancels a patient's waiting medicine alarms (`medicineReminderService.suspendNotifications`).
  final Future<void> Function(String patientId)? _suspendReminderAlarms;

  UserProfile? _currentUser;
  String? _token;
  String? _refreshToken;
  String? _pendingRefreshToken;
  Future<bool>? _refreshFuture;
  final Set<AuthListener> _listeners = {};
  bool _initialized = false;
  Future<UserProfile?>? _initialization;
  int _authEpoch = 0;
  Future<void> _persistenceQueue = Future.value();
  bool _sessionPersisted = true;

  UserProfile? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null && _token != null;

  /// False when the login could only be kept in memory (secure storage failed).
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
      _refreshToken = credentials.refreshToken;
      _pendingRefreshToken = credentials.pendingRefreshToken;
      _client
        ..setAuthToken(credentials.accessToken)
        ..setAccessExpiry(credentials.expiresAt);
      final profile = await _api.getProfile();
      if (epoch != _authEpoch) return _currentUser;
      _currentUser = profile;
      _client.setAccountId(profile.id);
      _sessionPersisted = true;
      completed = true;
      return profile;
    } catch (error) {
      if (epoch != _authEpoch) return _currentUser;
      if (error is VdaApiError && (error.status == 401 || error.status == 403)) {
        await _clearAuthentication();
        completed = true;
        return null;
      }
      // A timeout, offline phone or server failure does not prove the saved login is bad. Keep it.
      rethrow;
    } finally {
      if (epoch == _authEpoch) {
        _initialized = completed;
        _initialization = null;
        if (completed) _notify();
      }
    }
  }

  Future<UserProfile> signup(SignupRequest request) async {
    final epoch = ++_authEpoch;
    final response = await _api.signup(request.copyWith(phone: normalizePhone(request.phone)));
    await _acceptAuthentication(response, epoch);
    return response.user;
  }

  Future<UserProfile> login(String phone, String pin) async {
    final epoch = ++_authEpoch;
    final response = await _api.login(normalizePhone(phone), pin);
    await _acceptAuthentication(response, epoch);
    return response.user;
  }

  /// Saves the Profile tab's changes (auth.service.ts:105-116). A reply that arrives after the patient
  /// signed out or switched account is dropped, so it can never overwrite the newer login.
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    final user = _currentUser;
    if (user == null || _token == null) throw AppException('No authenticated user.');
    final epoch = _authEpoch;
    final updated = await _api.updateProfile(update);
    if (epoch != _authEpoch || _currentUser?.id != user.id) throw AppException('AUTH_OPERATION_SUPERSEDED');
    _currentUser = updated;
    _notify();
    return updated;
  }

  /// Reads the patient's profile again from the server (auth.service.ts:118-127); the app does this each time it
  /// comes back to the front. Only the copy in memory changes, as in the PWA. Returns null, changing nothing, when
  /// no one is signed in, or when the reply comes after a sign-out or account switch or is for another patient.
  /// Errors reach the caller.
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

  Future<void> logout() async {
    final epoch = ++_authEpoch;
    final userId = _currentUser?.id;
    final refreshToken = _refreshToken;
    // This patient's alarms stop before the session is revoked (auth.service.ts:134). As in the PWA, a failure
    // here stops the sign-out. PARITY TODO (push): unregister push here (:135).
    if (userId != null) await _suspendReminderAlarms?.call(userId);
    if (refreshToken != null) {
      try {
        await _api.revokeRefreshSession(refreshToken);
      } catch (_) {
        // Errors are ignored, as in the PWA.
      }
    }
    await _clearAuthentication(epoch);
    _initialized = true;
    _notify();
    // The saved chat session and prescription keys are a cache, not a credential (auth.service.ts:140-146).
    if (userId != null) await _patientCache.clear(userId);
  }

  /// Forgets the login without calling the server (used when a refresh is rejected).
  /// KNOWN ISSUE #55 (copied): the patient's medicine alarms are not cancelled, and as no patient is signed in
  /// afterwards, the next sign-in on this phone does not cancel them either.
  Future<void> invalidateAuthentication() async {
    final epoch = ++_authEpoch;
    await _clearAuthentication(epoch);
    _initialized = true;
    _notify();
  }

  Future<void> _acceptAuthentication(AuthResponse response, int epoch) async {
    if (epoch != _authEpoch) throw AppException('AUTH_OPERATION_SUPERSEDED');
    final user = response.user;
    final previousUserId = _currentUser?.id;
    final previousRefreshToken = _refreshToken;
    if (previousUserId != null && previousUserId != user.id) {
      // The previous patient's alarms stop (auth.service.ts:164). PARITY TODO (push): unregister push (:165).
      await _suspendReminderAlarms?.call(previousUserId);
      await _patientCache.clear(previousUserId);
      if (previousRefreshToken != null) {
        try {
          await _api.revokeRefreshSession(previousRefreshToken);
        } catch (_) {}
      }
    }
    if (epoch != _authEpoch) throw AppException('AUTH_OPERATION_SUPERSEDED');
    final credentials = StoredCredentials(
      accessToken: response.token,
      refreshToken: response.refreshToken,
      expiresAt: response.expiresAt,
    );
    var persisted = false;
    try {
      persisted = await _commitPersistedToken(epoch, credentials);
    } catch (_) {
      // The account is already signed in on the server. Keep it in memory only; never save it unencrypted.
      await _commitPersistedToken(epoch, null);
    }
    if (epoch != _authEpoch) throw AppException('AUTH_OPERATION_SUPERSEDED');
    _currentUser = user;
    _token = response.token;
    _refreshToken = response.refreshToken;
    _pendingRefreshToken = null;
    _sessionPersisted = persisted;
    _initialized = true;
    _client
      ..setAuthToken(response.token)
      ..setAccountId(user.id)
      ..setAccessExpiry(response.expiresAt);
    _initialization = null;
    _notify();
  }

  /// Last 10 digits, must start with 6-9 (auth.service.ts:198-202). The message is English-only in the PWA.
  static String normalizePhone(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    final last10 = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(last10)) {
      throw AppException('Please enter a valid 10-digit Indian mobile number');
    }
    return last10;
  }

  Future<void> _clearAuthentication([int? epoch]) async {
    final operationEpoch = epoch ?? _authEpoch;
    final cleared = await _commitPersistedToken(operationEpoch, null);
    if (!cleared || operationEpoch != _authEpoch) throw AppException('AUTH_OPERATION_SUPERSEDED');
    _currentUser = null;
    _token = null;
    _refreshToken = null;
    _pendingRefreshToken = null;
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

  /// Renews the access token with refresh-token rotation. Only one renewal runs at a time.
  Future<bool> renewSession() {
    final running = _refreshFuture;
    if (running != null) return running;
    if (_refreshToken == null) return Future.value(false);
    final renewal = _renew();
    _refreshFuture = renewal;
    return renewal.whenComplete(() {
      if (identical(_refreshFuture, renewal)) _refreshFuture = null;
    });
  }

  Future<bool> _renew() async {
    final epoch = _authEpoch;
    final oldRefreshToken = _refreshToken!;
    var nextRefreshToken = _pendingRefreshToken;
    if (nextRefreshToken == null) {
      nextRefreshToken = _newRefreshToken();
      final pending = StoredCredentials(
        accessToken: _token ?? '',
        refreshToken: oldRefreshToken,
        pendingRefreshToken: nextRefreshToken,
      );
      try {
        await _commitPersistedToken(epoch, pending);
      } catch (_) {
        _sessionPersisted = false;
        throw VdaApiError('Secure storage is unavailable. Please retry.', 0, code: 'SECURE_STORAGE_UNAVAILABLE');
      }
      if (epoch != _authEpoch) return false;
      _pendingRefreshToken = nextRefreshToken;
    }

    final AuthResponse response;
    try {
      response = await _api.refresh(oldRefreshToken, nextRefreshToken);
    } on VdaApiError catch (error) {
      if (error.status == 401 || error.status == 403) {
        if (epoch == _authEpoch) await invalidateAuthentication();
        return false;
      }
      rethrow;
    }
    if (epoch != _authEpoch || _refreshToken != oldRefreshToken) return false;
    final currentUser = _currentUser;
    if (response.refreshToken != nextRefreshToken || (currentUser != null && response.user.id != currentUser.id)) {
      await invalidateAuthentication();
      return false;
    }

    final credentials = StoredCredentials(
      accessToken: response.token,
      refreshToken: response.refreshToken,
      expiresAt: response.expiresAt,
    );
    // Keep the new tokens in memory even if saving fails: the server has already revoked the old one.
    _token = response.token;
    _refreshToken = response.refreshToken;
    _pendingRefreshToken = null;
    _currentUser = response.user;
    _client
      ..setAuthToken(response.token)
      ..setAccountId(response.user.id)
      ..setAccessExpiry(response.expiresAt);
    try {
      _sessionPersisted = await _commitPersistedToken(epoch, credentials);
    } catch (_) {
      _sessionPersisted = false; // The saved pending pair can recover this rotation on restart.
    }
    return true;
  }

  /// 32 random bytes as base64url without padding (auth.service.ts:269-270).
  String _newRefreshToken() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener(_currentUser);
    }
  }
}
