import 'package:dio/dio.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// The patient app's calls to the backend's prescription reader (`backend-fastapi/app/modules/rx`), with the
/// patient's own sign-in (`Authorization: Bearer …`, the token from `/rx/patient/login`).
class RxApi {
  RxApi(this._client);

  final ApiClient _client;

  static const uploadPath = '/api/v1/rx/uploads';
  static const statusPath = '/api/v1/rx/patient/prescriptions';
  static const planPath = '/api/v1/rx/patient/plan';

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

  /// The patient's recent photos and whether a prescription is approved. When the list alone cannot tell (a full
  /// list with no current plan in it), the plan says: an approved prescription is the plan.
  Future<RxStatus> status() async {
    if (!_client.isConfigured) throw const RxApiException(RxFailure.unavailable);
    final response = await _send('GET', statusPath, headers: _client.jsonHeaders());
    final RxStatus status;
    try {
      status = RxStatus.fromJson(response.data);
    } on FormatException {
      throw RxApiException(RxFailure.unavailable, status: response.status);
    }
    if (status.approved != null) return status;
    final plan = await _send('GET', planPath, headers: _client.jsonHeaders());
    final data = plan.data;
    if (data is! Map) throw RxApiException(RxFailure.unavailable, status: plan.status);
    return status.withApproved(data['prescription_id'] != null);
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
