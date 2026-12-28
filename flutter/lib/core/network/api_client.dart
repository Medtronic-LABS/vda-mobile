import 'dart:async';

import 'package:dio/dio.dart';

import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/core/network/trace_context.dart';

/// Called when the server no longer accepts the sign-in (HTTP 401 on a signed-in call).
typedef UnauthorizedHandler = void Function();

/// A finished HTTP exchange. The body is decoded JSON when the server sent JSON.
class ApiResponse {
  ApiResponse(this.status, this.data);

  final int status;
  final dynamic data;

  bool get ok => status >= 200 && status < 300;
}

/// The connection to the VDA backend.
///
/// - one total timeout per call, covering the whole response (20 s by default; PWA `fetchWithTimeout`,
///   vda-mobile/src/services/api.ts:133-205);
/// - one sign-in token, valid 30 days, with no renewal (the backend's patient sign-in): a 401 on a signed-in call
///   means the sign-in is no longer accepted (expired, MPIN changed or reset, account turned off), and the
///   [UnauthorizedHandler] takes the patient to the sign-in screen;
/// - a call made with another account's token is refused before it is sent;
/// - the same timeout and offline messages.
class ApiClient {
  ApiClient(this.baseUrl, {Dio? dio}) : _dio = dio ?? Dio();

  final String baseUrl;
  final Dio _dio;

  String? _authToken;
  UnauthorizedHandler? _unauthorizedHandler;

  bool get isConfigured => baseUrl.isNotEmpty;
  String? get authToken => _authToken;

  void setUnauthorizedHandler(UnauthorizedHandler handler) => _unauthorizedHandler = handler;
  void setAuthToken(String token) => _authToken = token;
  void clearAuthToken() => _authToken = null;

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

  /// Sign-up and sign-in: a 401 there means a wrong number or MPIN, not an expired sign-in.
  static final RegExp _signInEndpoint = RegExp(r'/api/v1/rx/patient/(?:signup|login)(?:\?|$)');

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
    final sentAuthorization = headers['Authorization'];
    if (authorized && sentAuthorization != 'Bearer $_authToken') throw _accountChanged();

    final sendHeaders = Map<String, String>.of(headers);
    // Observability addition (not in the PWA): one trace ID per request, random IDs only.
    sendHeaders.putIfAbsent('traceparent', newTraceparent);

    final cancelToken = CancelToken();
    var timedOut = false;
    final timer = Timer(timeoutFor(url), () {
      timedOut = true;
      cancelToken.cancel('timeout');
    });
    try {
      final response = await _request(method, url, sendHeaders, body, cancelToken, responseType);
      // Only a refusal of the sign-in in use now: a late answer for an earlier account changes nothing.
      if (response.statusCode == 401 &&
          authorized &&
          !_signInEndpoint.hasMatch(url) &&
          sentAuthorization == 'Bearer $_authToken') {
        _unauthorizedHandler?.call();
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
