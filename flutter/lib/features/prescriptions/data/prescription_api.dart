import 'package:dio/dio.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// The two prescription calls the patient app makes (PWA `api.ts`: uploadPrescription 775-805,
/// getCurrentPrescriptionState 864-871).
class PrescriptionApi {
  PrescriptionApi(this._client);

  final ApiClient _client;

  /// Uploads a prescription photo or PDF to the patient's session: multipart with one part, `file`.
  ///
  /// Like the PWA: only the `Authorization` header (the multipart boundary is set by the HTTP library), no
  /// Idempotency-Key, 90 s for the whole call (ApiClient.timeoutFor), and no retry after a 401.
  /// KNOWN ISSUE #46 (copied): the session id is not URL-encoded here, unlike other calls.
  Future<PrescriptionRecord> upload(String sessionId, PrescriptionFile file) async {
    // The PWA returns null here and then fails on it (App.tsx:1004); a release build always has a base URL.
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final token = _client.authToken;
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(file.bytes, filename: file.name, contentType: DioMediaType.parse(file.mimeType)),
    });
    final response = await _client.send(
      'POST',
      '${_client.baseUrl}/api/v1/sessions/$sessionId/prescriptions',
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      body: form,
    );
    if (!response.ok) {
      // KNOWN ISSUE #2 (copied): reads a top-level `message`, so the patient sees "Upload failed with status N".
      throw AppException(topLevelErrorMessage(response.data) ?? 'Upload failed with status ${response.status}');
    }
    return PrescriptionRecord.fromJson(response.data as Map<String, dynamic>);
  }

  /// The prescription status: the verified plan and the newest submission. 20 s timeout; accepts `{data: …}` or
  /// the plain object, like the PWA's `request()` (api.ts:287-315).
  Future<CurrentPrescriptionState> current(String sessionId) async {
    if (!_client.isConfigured) throw VdaApiError('VDA service is unavailable.', 0, code: 'BACKEND_UNAVAILABLE');
    final response = await _client.send(
      'GET',
      '${_client.baseUrl}/api/v1/sessions/${Uri.encodeComponent(sessionId)}/prescriptions/current',
      headers: _client.jsonHeaders(),
    );
    if (!response.ok) throw AppException('API Error ${response.status}');
    final json = response.data;
    final data = json is Map && json.containsKey('data') ? json['data'] : json;
    return CurrentPrescriptionState.fromJson(data as Map<String, dynamic>);
  }

  /// Tells the chat backend which verified plan the patient follows and their confirmed reminder times
  /// (`refreshPrescriptionSessionContext`, api.ts:627-653). [recordId] is the database record id from the status
  /// reply, not the public `prescriptionId`. Does nothing when no backend is configured, like the PWA.
  Future<void> refreshContext(
    String sessionId,
    String recordId,
    int planRevision,
    List<({String medicineName, List<String> times})> reminders,
  ) async {
    if (!_client.isConfigured) return;
    final response = await _client.send(
      'POST',
      '${_client.baseUrl}/api/v1/sessions/${Uri.encodeComponent(sessionId)}/prescription-context',
      headers: _client.jsonHeaders(),
      body: {
        'prescription_id': recordId,
        'plan_revision': planRevision,
        'reminders': [
          for (final reminder in reminders) {'medicine_name': reminder.medicineName, 'reminder_times': reminder.times},
        ],
      },
    );
    if (!response.ok) throw AppException('Prescription context API error ${response.status}');
  }
}
