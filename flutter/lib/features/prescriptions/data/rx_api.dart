import 'package:dio/dio.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// The patient app's two calls to the backend's prescription reader (`backend-fastapi/app/modules/rx`).
///
/// Both send the app's own login (`Authorization: Bearer …`). AGREED WITH AKASH (25 Dec 2026): the reader will
/// accept it on these two routes, which today take only a patient link code (`X-Rx-Link`) or a staff login, and
/// the status will carry each photo's `id` and the patient's `approved` flag. Until that is in `dev` the server
/// answers 401, which the app shows as "please sign in again".
class RxApi {
  RxApi(this._client);

  final ApiClient _client;

  static const uploadPath = '/api/v1/rx/uploads';
  static const statusPath = '/api/v1/rx/link';

  /// Sends one prescription photo: multipart with one part, `photo` (the reader's form field). 90 s for the whole
  /// call ([ApiClient.timeoutFor]); no retry, so a photo is never sent twice.
  Future<RxUploadResult> upload(PrescriptionFile photo) async {
    if (!_client.isConfigured) throw const RxApiException(RxFailure.unavailable);
    final token = _client.authToken;
    final form = FormData.fromMap({
      'photo': MultipartFile.fromBytes(
        photo.bytes,
        filename: photo.name,
        contentType: DioMediaType.parse(photo.mimeType),
      ),
    });
    final response = await _send(
      'POST',
      uploadPath,
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      body: form,
    );
    try {
      return RxUploadResult.fromJson(response.data);
    } on FormatException {
      throw RxApiException(RxFailure.unavailable, status: response.status);
    }
  }

  /// The patient's recent photos and whether a prescription is approved.
  Future<RxStatus> status() async {
    if (!_client.isConfigured) throw const RxApiException(RxFailure.unavailable);
    final response = await _send('GET', statusPath, headers: _client.jsonHeaders());
    try {
      return RxStatus.fromJson(response.data);
    } on FormatException {
      throw RxApiException(RxFailure.unavailable, status: response.status);
    }
  }

  /// One call; a status that is not a success, or no answer at all, becomes an [RxApiException].
  Future<ApiResponse> _send(String method, String path, {required Map<String, String> headers, Object? body}) async {
    final ApiResponse response;
    try {
      response = await _client.send(method, '${_client.baseUrl}$path', headers: headers, body: body);
    } on VdaApiError catch (error) {
      // No connection or a timeout (status 0), or the login changed or was renewed mid-call.
      throw RxApiException(
        error.status == 0 && error.code?.startsWith('AUTH_') != true ? RxFailure.network : RxFailure.signIn,
      );
    }
    if (!response.ok) {
      throw RxApiException(RxApiException.failureForStatus(response.status), status: response.status);
    }
    return response;
  }
}
