import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/directions/data/directions_api.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

import '../../../helpers/test_fakes.dart';
import '../directions_samples.dart';

void main() {
  late FakeHttpAdapter adapter;
  late ApiClient client;
  late ResponseBody Function(RequestOptions request) reply;

  setUp(() {
    reply = (request) => jsonReply(200, answerJson());
    adapter = FakeHttpAdapter((request) => reply(request));
    client = ApiClient('http://backend.test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
  });

  test('nearby asks by village code', () async {
    reply = (_) => jsonReply(200, {
      'facilities': [centreJson()],
    });
    final api = DirectionsApi(client);
    final nearby = await api.nearby('63510');
    expect(nearby.centres.single.id, 'FBD-083');
    expect(adapter.requests.single.uri.queryParameters['villageCode'], '63510');
  });

  test('directions send the need and the village code in the body, never a GPS point', () async {
    final api = DirectionsApi(client);
    final answer = await api.directions(need: DirectionsNeed.emergency, villageCode: '63510');
    expect(answer.centre!.id, 'FBD-083');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), 'http://backend.test/api/v1/directions');
    final body = request.data is String ? jsonDecode(request.data as String) : request.data;
    expect(body, {'need': 'emergency', 'villageCode': '63510'});

    await api.directions(
      need: DirectionsNeed.hospital,
      villageCode: '63510',
      facilityId: 'FBD-084',
      includePrivate: true,
    );
    final second = adapter.requests.last.data;
    expect(second is String ? jsonDecode(second) : second, {
      'need': 'hospital',
      'villageCode': '63510',
      'facilityId': 'FBD-084',
      'includePrivate': true,
    });
  });

  test('every directions call goes to our own backend with the patient\'s login', () async {
    await DirectionsApi(client).nearby('63510');
    expect(adapter.requests.last.uri.toString(), startsWith('http://backend.test/api/v1/directions/nearby'));
    expect(adapter.requests.last.headers['Authorization'], 'Bearer token-1');
  });

  test('a reply wrapped in "data" is read too', () async {
    reply = (_) => jsonReply(200, {'data': answerJson()});
    final answer = await DirectionsApi(client).directions(need: DirectionsNeed.hospital, villageCode: '63510');
    expect(answer.status, DirectionsStatus.ok);
  });

  test('a failed call and a missing address are errors', () async {
    reply = (_) => jsonReply(404, {'error': 'unknown village'});
    final api = DirectionsApi(client);
    await expectLater(api.nearby('nope'), throwsA(isA<AppException>()));

    final unset = DirectionsApi(ApiClient(''));
    expect(unset.isConfigured, isFalse);
    await expectLater(unset.nearby('x'), throwsA(isA<AppException>()));
  });

  test('not in the PWA: locate sends the rounded position in the body and reads the village', () async {
    reply = (_) => jsonReply(200, {'status': 'ok', 'village': harphala.toJson(), 'inside': true, 'others': []});
    final api = DirectionsApi(client);
    final village = await api.locate(RoundedPosition.rounded(28.2221234, 77.4494321, accuracyM: 12));
    expect(village, harphala);
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), 'http://backend.test/api/v1/directions/locate'); // nothing in the address
    final body = request.data is String ? jsonDecode(request.data as String) : request.data;
    expect(body, {
      'gps': {'lat': 28.222, 'lon': 77.449, 'accuracy': 100.0},
    });

    for (final status in ['outside', 'rough']) {
      reply = (_) => jsonReply(200, {'status': status, 'village': null});
      expect(await api.locate(const RoundedPosition(28.392, 77.299)), isNull);
    }
  });
}
