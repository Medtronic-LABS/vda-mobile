import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

/// The two directory calls behind the Hospitals & Schemes tab (PWA `api.ts`: getFacilities 898-907,
/// getSchemes 909-918). The server picks the patient's registered state and district itself. Not in the PWA: with
/// [RoundedPosition] (rounded to about 100 m) the server lists the nearest first.
class FacilitiesApi {
  FacilitiesApi(this._client);

  final ApiClient _client;

  Future<FacilityDirectory> facilities({RoundedPosition? near}) async {
    final query = near == null ? '' : '?${Uri(queryParameters: near.query).query}';
    return FacilityDirectory.fromJson(await _get('/api/v1/patient/facilities$query', 'Facility directory error'));
  }

  Future<SchemeDirectory> schemes() async =>
      SchemeDirectory.fromJson(await _get('/api/v1/patient/schemes', 'Scheme directory error'));

  /// Like the PWA: no call without a login, 20 s timeout, and the reply may come as `{data: …}` or plain.
  Future<Map<String, dynamic>> _get(String path, String errorPrefix) async {
    if (_client.authToken == null) throw AppException('AUTHENTICATION_REQUIRED');
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send('GET', '${_client.baseUrl}$path', headers: _client.jsonHeaders());
    if (!response.ok) throw AppException('$errorPrefix ${response.status}');
    final json = response.data;
    final data = json is Map && json.containsKey('data') ? json['data'] : json;
    return data as Map<String, dynamic>;
  }
}
