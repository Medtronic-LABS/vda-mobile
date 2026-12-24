import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

/// The directions calls: the backend's directions module (backend-fastapi/app/modules/directions, docs/directions.md).
/// Not in the PWA.
///
/// They go to our own backend with the patient's login, like every other call. The app sends a village code; a GPS
/// point, when the patient allows it, goes in the body (never in the address, where it would be logged) and only to
/// find the village.
class DirectionsApi {
  DirectionsApi(this._client);

  final ApiClient _client;

  bool get isConfigured => _client.baseUrl.isNotEmpty;

  Future<NearbyCentres> nearby(String villageCode) async => NearbyCentres.fromJson(
    await _call(
      'GET',
      '/api/v1/directions/nearby?villageCode=${Uri.encodeQueryComponent(villageCode)}',
      'Nearby error',
    ),
  );

  /// The village the phone is in: null when the position is too rough, or not in or near a village we cover (in
  /// the city, say). The position goes in the body.
  Future<DirectionsVillage?> locate(RoundedPosition position) async {
    final reply = await _call('POST', '/api/v1/directions/locate', 'Locate error', {'gps': position.gps});
    final village = reply['village'];
    return reply['status'] == 'ok' && village is Map<String, dynamic> ? DirectionsVillage.fromJson(village) : null;
  }

  Future<DirectionsAnswer> directions({
    required DirectionsNeed need,
    required String villageCode,
    String? facilityId,
    bool includePrivate = false,
  }) async => DirectionsAnswer.fromJson(
    await _call('POST', '/api/v1/directions', 'Directions error', {
      'need': need.name,
      'villageCode': villageCode,
      'facilityId': ?facilityId,
      if (includePrivate) 'includePrivate': true,
    }),
  );

  Future<Map<String, dynamic>> _call(String method, String path, String errorPrefix, [Object? body]) async {
    if (!isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send(method, '${_client.baseUrl}$path', headers: _client.jsonHeaders(), body: body);
    if (!response.ok) throw AppException('$errorPrefix ${response.status}');
    final json = response.data;
    final data = json is Map && json.containsKey('data') ? json['data'] : json;
    return data as Map<String, dynamic>;
  }
}
