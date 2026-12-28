import 'dart:async';

import 'package:dio/dio.dart';

import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/core/network/trace_context.dart';

typedef RefreshHandler = Future<bool> Function();

/// A finished HTTP exchange. The body is decoded JSON when the server sent JSON.
class ApiResponse {
  ApiResponse(this.status, this.data);

  final int status;
  final dynamic data;

  bool get ok => status >= 200 && status < 300;
}

/// The connection to the VDA backend.
///
/// Copies the PWA's `fetchWithTimeout` rules (vda-mobile/src/services/api.ts:133-205):
/// - one total timeout per call, covering the whole response (20 s by default);
/// - renew the login 60 s before the access token expires;
/// - after a 401, renew once and retry only if the call is safe to repeat (GET, HEAD or has an Idempotency-Key);
/// - stop if the signed-in account changed while the call was running;
/// - the same timeout and offline messages.
class ApiClient {
  ApiClient(this.baseUrl, {Dio? dio}) : _dio = dio ?? Dio();

  final String baseUrl;
  final Dio _dio;

  String? _authToken;
  String? _accountId;
  RefreshHandler? _refreshHandler;
  DateTime? _accessExpiresAt;

  bool get isConfigured => baseUrl.isNotEmpty;
  String? get authToken => _authToken;

  void setRefreshHandler(RefreshHandler handler) => _refreshHandler = handler;
  void setAuthToken(String token) => _authToken = token;
  void setAccountId(String? id) => _accountId = id;

  void setAccessExpiry(String? isoTime) {
    _accessExpiresAt = isoTime == null ? null : DateTime.tryParse(isoTime);
  }

  void clearAuthToken() {
    _authToken = null;
    _accessExpiresAt = null;
    _accountId = null;
  }

  /// Headers for JSON calls; adds the bearer token when signed in (PWA `getHeaders`, api.ts:253-262).
  Map<String, String> jsonHeaders() => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (_authToken != null) 'Authorization': 'Bearer $_authToken',
  };

  /// Total time allowed per call, chosen by URL (PWA `timeoutMs`, api.ts:133-140).
  static Duration timeoutFor(String url) {
    if (RegExp(r'/turns(?:\?|$)').hasMatch(url)) return const Duration(seconds: 120);
    if (RegExp(r'/voice/tts$').hasMatch(url)) return const Duration(seconds: 150);
    if (RegExp(r'/voice/stt$').hasMatch(url)) return const Duration(seconds: 45);
    if (RegExp(r'/reports(?:/|\?|$)').hasMatch(url)) return const Duration(seconds: 150);
    if (RegExp(r'/prescriptions(?:\?|$)').hasMatch(url)) return const Duration(seconds: 90);
    // A prescription photo for the reader (up to 15 MB on the server) can be slow on a village connection.
    if (RegExp(r'/rx/uploads$').hasMatch(url)) return const Duration(seconds: 90);
    return const Duration(seconds: 20);
  }

  static final RegExp _authEndpoint = RegExp(r'/api/v1/auth/(?:signup|login|refresh|logout)(?:\?|$)');

  VdaApiError _accountChanged() =>
      VdaApiError('Account changed. Please retry this action.', 0, code: 'AUTH_OPERATION_SUPERSEDED');

  Future<ApiResponse> send(
    String method,
    String url, {
    Map<String, String> headers = const {},
    Object? body,
    ResponseType responseType = ResponseType.json,
  }) async {
    final authorized = headers.containsKey('Authorization');
    final authEndpoint = _authEndpoint.hasMatch(url);
    final requestAccountId = _accountId;
    if (authorized && headers['Authorization'] != 'Bearer $_authToken') throw _accountChanged();

    final expiresAt = _accessExpiresAt;
    if (authorized &&
        !authEndpoint &&
        _refreshHandler != null &&
        expiresAt != null &&
        !DateTime.now().isBefore(expiresAt.subtract(const Duration(seconds: 60)))) {
      await _refreshHandler!();
    }

    final sendHeaders = Map<String, String>.of(headers);
    if (authorized && requestAccountId != null && _accountId != requestAccountId) throw _accountChanged();
    if (authorized && _authToken != null) sendHeaders['Authorization'] = 'Bearer $_authToken';
    // Observability addition (not in the PWA): one trace ID per request, random IDs only.
    sendHeaders.putIfAbsent('traceparent', newTraceparent);

    final cancelToken = CancelToken();
    var timedOut = false;
    final timer = Timer(timeoutFor(url), () {
      timedOut = true;
      cancelToken.cancel('timeout');
    });
    try {
      final sentAuthorization = sendHeaders['Authorization'];
      var response = await _request(method, url, sendHeaders, body, cancelToken, responseType);
      if (response.statusCode == 401 && authorized && !authEndpoint && _refreshHandler != null) {
        final renewed = (_authToken != null && sentAuthorization != 'Bearer $_authToken')
            ? true
            : await _refreshHandler!();
        if (requestAccountId != null && _accountId != requestAccountId) throw _accountChanged();
        if (renewed && _authToken != null) {
          final upper = method.toUpperCase();
          final safeRetry = upper == 'GET' || upper == 'HEAD' || sendHeaders.containsKey('Idempotency-Key');
          if (!safeRetry) {
            throw VdaApiError('Sign-in renewed. Please retry this action.', 0, code: 'AUTH_RETRY_REQUIRED');
          }
          sendHeaders['Authorization'] = 'Bearer $_authToken';
          response = await _request(method, url, sendHeaders, body, cancelToken, responseType);
        }
      }
      return ApiResponse(response.statusCode ?? 0, response.data);
    } on DioException {
      if (timedOut) {
        throw VdaApiError(
          'Connection timed out. Please retry.',
          0,
          code: 'REQUEST_TIMEOUT',
          patientSafeMessage: 'The connection timed out. Please retry.',
        );
      }
      throw VdaApiError(
        'Connection unavailable. Please retry.',
        0,
        code: 'NETWORK_UNAVAILABLE',
        patientSafeMessage: 'The network is unavailable. Please retry when connected.',
      );
    } finally {
      timer.cancel();
    }
  }

  Future<Response<dynamic>> _request(
    String method,
    String url,
    Map<String, String> headers,
    Object? body,
    CancelToken cancelToken,
    ResponseType responseType,
  ) {
    return _dio.request<dynamic>(
      url,
      data: body,
      cancelToken: cancelToken,
      options: Options(
        method: method,
        headers: headers,
        responseType: responseType,
        // Every status comes back as a response; callers decide what is an error, like fetch().
        validateStatus: (_) => true,
      ),
    );
  }

  /// Builds an error from the backend's error body (PWA `apiError`, api.ts:264-282).
  /// The backend nests it: `{ error: { code, message, patient_safe_message } }`.
  static VdaApiError apiError(ApiResponse response, String fallback) {
    final payload = response.data is Map ? response.data as Map : const {};
    final rawError = payload['error'];
    final nested = rawError is Map ? rawError : null;
    final code = _text(nested?['code']) ?? _text(payload['code']) ?? (rawError is String ? _text(rawError) : null);
    final message = _text(nested?['message']) ?? _text(payload['message']) ?? code ?? fallback;
    return VdaApiError(
      message,
      response.status,
      code: code,
      patientSafeMessage: nested?['patient_safe_message'] ?? payload['patient_safe_message'],
    );
  }

  /// JavaScript `value || undefined` for text: empty or missing counts as nothing.
  static String? _text(Object? value) => value is String && value.isNotEmpty ? value : null;
}
