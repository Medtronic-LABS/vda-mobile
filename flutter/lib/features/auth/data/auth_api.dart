import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

/// The login and profile calls (PWA `api.ts`: signup 324-344, login 349-369, getProfile 371-376,
/// updateProfile 381-398, refresh 219-225, revokeRefreshSession 227-231).
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  static const _jsonOnly = {'Content-Type': 'application/json', 'Accept': 'application/json'};

  String _url(String path) => '${_client.baseUrl}$path';

  Future<AuthResponse> signup(SignupRequest request) async {
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send(
      'POST',
      _url('/api/v1/auth/signup'),
      headers: _jsonOnly,
      body: request.toJson(),
    );
    if (!response.ok) {
      throw AppException(topLevelErrorMessage(response.data) ?? 'Signup failed with status ${response.status}');
    }
    return AuthResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AuthResponse> login(String phone, String pin) async {
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send(
      'POST',
      _url('/api/v1/auth/login'),
      headers: _jsonOnly,
      body: {'phone': phone, 'pin': pin},
    );
    if (!response.ok) {
      throw AppException(topLevelErrorMessage(response.data) ?? 'Login failed with status ${response.status}');
    }
    return AuthResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<UserProfile> getProfile() async {
    if (!_client.isConfigured || _client.authToken == null) throw AppException('AUTHENTICATION_REQUIRED');
    final response = await _client.send('GET', _url('/api/v1/auth/profile'), headers: _client.jsonHeaders());
    if (!response.ok) {
      throw ApiClient.apiError(response, 'Profile validation failed with status ${response.status}');
    }
    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send(
      'PUT',
      _url('/api/v1/auth/profile'),
      headers: _client.jsonHeaders(),
      body: update.toJson(),
    );
    if (!response.ok) {
      throw AppException(topLevelErrorMessage(response.data) ?? 'Update profile failed with status ${response.status}');
    }
    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AuthResponse> refresh(String refreshToken, String nextRefreshToken) async {
    final response = await _client.send(
      'POST',
      _url('/api/v1/auth/refresh'),
      headers: const {'Content-Type': 'application/json'},
      body: {'refreshToken': refreshToken, 'nextRefreshToken': nextRefreshToken},
    );
    if (!response.ok) throw ApiClient.apiError(response, 'Your session has expired. Please sign in again.');
    return AuthResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> revokeRefreshSession(String refreshToken) async {
    await _client.send(
      'POST',
      _url('/api/v1/auth/logout'),
      headers: const {'Content-Type': 'application/json'},
      body: {'refreshToken': refreshToken},
    );
  }
}
