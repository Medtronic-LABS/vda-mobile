import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/facilities/data/facilities_api.dart';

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
}
