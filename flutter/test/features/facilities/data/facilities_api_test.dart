import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/facilities/data/facilities_api.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeHttpAdapter adapter;
  late ApiClient client;
  late FacilitiesApi api;
  late ResponseBody Function(RequestOptions request) reply;

  final facilityReply = {
    'scope': {'state': 'Haryana', 'district': 'Faridabad', 'matchType': 'AREA'},
    'facilities': [
      {
        'id': 'f-1',
        'name': 'BK Civil Hospital',
        'facilityType': 'PUBLIC',
        'ownership': null,
        'address': 'Sector 1',
        'city': 'Faridabad',
        'district': 'Faridabad',
        'state': 'Haryana',
        'contactNumber': '0129-2222222',
        'schemes': ['PMJAY'],
        'pmjayListed': true,
        'iphsLevel': 'DISTRICT_HOSPITAL',
        'emergencyCapability': 'UNKNOWN',
        'distanceKm': null,
        'travelTimeMinutes': null,
        'sourceKind': 'STRUCTURED_FACILITY_DATABASE',
        'sourceVersion': null,
      },
    ],
    'notice': 'Facilities are matched to your registered area.',
  };

  setUp(() {
    reply = (request) => jsonReply(200, request.path.endsWith('/facilities') ? facilityReply : {'schemes': []});
    adapter = FakeHttpAdapter((request) => reply(request));
    client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
    api = FacilitiesApi(client);
  });

  test('GET /patient/facilities with the login header; reads the area and every shown field', () async {
    final directory = await api.facilities();

    final request = adapter.requests.single;
    expect(request.method, 'GET');
    expect(request.path, 'http://test/api/v1/patient/facilities');
    expect(request.headers['Authorization'], 'Bearer token-1');
    expect(directory.scope?.district, 'Faridabad');
    expect(directory.scope?.state, 'Haryana');
    final facility = directory.facilities.single;
    expect(
      [facility.id, facility.name, facility.facilityType, facility.ownership, facility.address, facility.contactNumber],
      ['f-1', 'BK Civil Hospital', 'PUBLIC', null, 'Sector 1', '0129-2222222'],
    );
    expect(facility.pmjayListed, isTrue);
  });

  test('GET /patient/schemes, also when the reply is wrapped in {data: …}', () async {
    reply = (_) => jsonReply(200, {
      'data': {
        'state': 'Haryana',
        'eligibilityStatus': 'ELIGIBILITY_CHECK_REQUIRED',
        'schemes': [
          {
            'id': 's-1',
            'name': 'Ayushman Bharat PM-JAY',
            'description': 'Cashless treatment',
            'geographyScope': 'NATIONAL',
            'state': null,
            'eligibilityCriteria': 'SECC families',
            'benefitsDescription': 'Up to 5 lakh',
            'coverageInformation': 'Not shown',
            'requiredDocuments': ['Aadhaar', 'Ration card'],
            'applicationProcess': 'Visit an empanelled hospital',
            'officialUrl': 'https://pmjay.gov.in',
            'helpline': '14555',
            'sourceVersion': 'v1',
            'eligibilityStatus': 'ELIGIBILITY_CHECK_REQUIRED',
          },
        ],
        'notice': 'Eligibility requires official verification through the scheme authority.',
      },
    });
    final scheme = (await api.schemes()).schemes.single;

    expect(adapter.requests.single.path, 'http://test/api/v1/patient/schemes');
    expect(scheme.name, 'Ayushman Bharat PM-JAY');
    expect(scheme.requiredDocuments, ['Aadhaar', 'Ration card']);
    expect([scheme.helpline, scheme.officialUrl], ['14555', 'https://pmjay.gov.in']);
  });

  test('a server error fails with the PWA messages', () async {
    reply = (_) => jsonReply(503, {'message': 'down'});
    await expectLater(
      api.facilities(),
      throwsA(isA<AppException>().having((e) => e.message, 'message', 'Facility directory error 503')),
    );
    await expectLater(
      api.schemes(),
      throwsA(isA<AppException>().having((e) => e.message, 'message', 'Scheme directory error 503')),
    );
  });

  test('without a login nothing is sent', () async {
    client.clearAuthToken();
    await expectLater(
      api.facilities(),
      throwsA(isA<AppException>().having((e) => e.message, 'message', 'AUTHENTICATION_REQUIRED')),
    );
    expect(adapter.requests, isEmpty);
  });

  test('not in the PWA: a position is sent rounded to about 100 m, and the nearest-first reply is read', () async {
    reply = (_) => jsonReply(200, {
      'scope': {'state': 'Haryana', 'district': 'Faridabad', 'matchType': 'NEAREST'},
      'facilities': [
        {'id': 'f-2', 'name': 'PHC Mohna', 'distanceKm': 0.8, 'locationAccuracy': 'PLACE'},
        {'id': 'f-3', 'name': 'PHC Seekri', 'distanceKm': 2, 'locationAccuracy': 'AREA'},
        {'id': 'f-4', 'name': 'Not placed yet', 'distanceKm': null, 'locationAccuracy': null},
      ],
    });

    final directory = await api.facilities(near: RoundedPosition.rounded(28.2221234, 77.4494321));

    final request = adapter.requests.single;
    expect(request.uri.path, '/api/v1/patient/facilities');
    expect(request.uri.queryParameters, {'latitude': '28.222', 'longitude': '77.449'});
    expect(directory.nearest, isTrue);
    expect([for (final f in directory.facilities) f.distanceKm], [0.8, 2.0, null]);
    expect([for (final f in directory.facilities) f.approximateLocation], [false, true, false]);
  });

  test('a position is rounded to 3 decimals', () {
    expect(RoundedPosition.rounded(28.3401234, 77.3605678), const RoundedPosition(28.34, 77.361));
    expect(const RoundedPosition(28.34, 77.361).query, {'latitude': '28.340', 'longitude': '77.361'});
  });

  test('without a position the area reply is not "nearest"', () async {
    expect((await api.facilities()).nearest, isFalse);
  });

  test('the phone\'s accuracy is rounded up to 100 m, and is not part of the place', () {
    expect(RoundedPosition.rounded(28.2221, 77.4494, accuracyM: 12).accuracyM, 100);
    expect(RoundedPosition.rounded(28.2221, 77.4494, accuracyM: 2001).accuracyM, 2100);
    expect(RoundedPosition.rounded(28.2221, 77.4494, accuracyM: 0).accuracyM, isNull);
    expect(RoundedPosition.rounded(28.2221, 77.4494, accuracyM: 12), const RoundedPosition(28.222, 77.449));
    expect(const RoundedPosition(28.222, 77.449).gps, {'lat': 28.222, 'lon': 77.449});
  });
}
