import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';

/// The patient's sign-in calls (`backend-fastapi/app/modules/rx`, Akash's API reference of 28 Dec 2026).
///
/// Mobile number + MPIN is the only sign-in of the app; `/auth/...` is not used. Every failure becomes an
/// [AuthException] with its own translated message on screen.
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  static const signupPath = '/api/v1/rx/patient/signup';
  static const loginPath = '/api/v1/rx/patient/login';
  static const mePath = '/api/v1/rx/patient/me';
  static const profilePath = '/api/v1/rx/patient/profile';
  static const mpinPath = '/api/v1/rx/patient/mpin';

  static const _jsonOnly = {'Content-Type': 'application/json', 'Accept': 'application/json'};

  /// `POST /rx/patient/signup` → 201 `{token, patient}`.
  Future<AuthResponse> signup(SignupRequest request) async =>
      _authResponse(await _send('POST', signupPath, headers: _jsonOnly, body: request.toJson(), signIn: true));

  /// `POST /rx/patient/login {phone, mpin}` → 200 `{token, patient}`.
  Future<AuthResponse> login(String phone, String mpin) async => _authResponse(
    await _send('POST', loginPath, headers: _jsonOnly, body: {'phone': phone, 'mpin': mpin}, signIn: true),
  );

  /// `GET /rx/patient/me` → the patient with the profile.
  Future<UserProfile> getProfile() async {
    _requireSignIn();
    return _patient(await _send('GET', mePath, headers: _client.jsonHeaders()));
  }

  /// `POST /rx/patient/profile` → the patient with the profile. Only the fields sent change.
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    _requireSignIn();
    return _patient(await _send('POST', profilePath, headers: _client.jsonHeaders(), body: update.toJson()));
  }

  /// `POST /rx/patient/mpin {current, new}` → `{"ok": true}`. The server then signs this patient out everywhere,
  /// this phone included: the caller signs in again with the new MPIN.
  Future<void> changeMpin(String current, String next) async {
    _requireSignIn();
    await _send('POST', mpinPath, headers: _client.jsonHeaders(), body: {'current': current, 'new': next});
  }

  void _requireSignIn() {
    if (_client.authToken == null) throw const AuthException(AuthFailure.signInAgain);
  }

  /// One call; no answer, or an answer that is not a success, becomes an [AuthException].
  Future<ApiResponse> _send(
    String method,
    String path, {
    required Map<String, String> headers,
    Object? body,
    bool signIn = false,
  }) async {
    if (!_client.isConfigured) throw const AuthException(AuthFailure.unavailable);
    final ApiResponse response;
    try {
      response = await _client.send(method, '${_client.baseUrl}$path', headers: headers, body: body);
    } on VdaApiError catch (error) {
      // No connection or a timeout (status 0), or the account changed while the call ran.
      throw AuthException(
        error.code == 'AUTH_OPERATION_SUPERSEDED' ? AuthFailure.signInAgain : AuthFailure.network,
        status: error.status,
      );
    }
    if (!response.ok) {
      throw AuthException(authFailureFor(response.status, response.data, signIn: signIn), status: response.status);
    }
    return response;
  }

  static AuthResponse _authResponse(ApiResponse response) {
    try {
      return AuthResponse.fromJson(response.data as Map<String, dynamic>);
    } catch (_) {
      throw AuthException(AuthFailure.unavailable, status: response.status);
    }
  }

  static UserProfile _patient(ApiResponse response) {
    try {
      return UserProfile.fromJson(response.data as Map<String, dynamic>);
    } catch (_) {
      throw AuthException(AuthFailure.unavailable, status: response.status);
    }
  }
}
