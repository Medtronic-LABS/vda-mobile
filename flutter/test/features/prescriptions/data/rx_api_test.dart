import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_api.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeHttpAdapter adapter;
  late RxApi api;
  late ResponseBody Function(RequestOptions request) reply;

  final photo = PrescriptionFile(
    bytes: Uint8List.fromList([1, 2, 3]),
    name: 'prescription-1.jpg',
    mimeType: 'image/jpeg',
  );

  setUp(() {
    reply = (_) => jsonReply(200, {'status': 'uploaded', 'id': 41});
    adapter = FakeHttpAdapter((request) => reply(request));
    final client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
    api = RxApi(client);
  });

  Future<RxFailure> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on RxApiException catch (error) {
      return error.failure;
    }
    fail('expected an RxApiException');
  }

  group('upload', () {
    test('one multipart part named photo, with the app login, to the reader', () async {
      final result = await api.upload(photo);

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, 'http://test/api/v1/rx/uploads');
      expect(request.headers['Authorization'], 'Bearer token-1');
      expect(request.headers.containsKey('X-Rx-Link'), isFalse);
      final form = request.data as FormData;
      expect(form.fields, isEmpty);
      expect(form.files.single.key, 'photo');
      expect(form.files.single.value.filename, 'prescription-1.jpg');
      expect(form.files.single.value.contentType.toString(), 'image/jpeg');
      expect((result as RxUploaded).id, 41);
    });

    test('a photo that is not clear comes back as retake, with its problems', () async {
      reply = (_) => jsonReply(200, {
        'status': 'retake',
        'problems': ['too_bright'],
      });
      final result = await api.upload(photo);
      expect((result as RxRetake).problems, [RxPhotoProblem.tooBright]);
    });

    test('server refusals become the patient-facing failures', () async {
      reply = (_) => jsonReply(400, {'detail': 'not a photo'});
      expect(await failureOf(api.upload(photo)), RxFailure.notAPhoto);
      reply = (_) => jsonReply(413, {'detail': 'too large'});
      expect(await failureOf(api.upload(photo)), RxFailure.tooLarge);
      reply = (_) => jsonReply(429, {'detail': 'Too many photos today'});
      expect(await failureOf(api.upload(photo)), RxFailure.tooManyToday);
      reply = (_) => jsonReply(404, {'detail': 'Not Found'});
      expect(await failureOf(api.upload(photo)), RxFailure.unavailable);
      reply = (_) => jsonReply(200, {'status': 'something new'});
      expect(await failureOf(api.upload(photo)), RxFailure.unavailable);
    });

    test('no connection', () async {
      reply = (request) => throw DioException(requestOptions: request, type: DioExceptionType.connectionError);
      expect(await failureOf(api.upload(photo)), RxFailure.network);
    });

    test('a 401 is "sign in", and the photo is never sent twice', () async {
      reply = (_) => jsonReply(401, {'detail': 'Not authenticated'});
      expect(await failureOf(api.upload(photo)), RxFailure.signIn);
      expect(adapter.requests, hasLength(1));
    });

    test('no server address: unavailable, nothing sent', () async {
      final empty = RxApi(ApiClient('', dio: Dio()..httpClientAdapter = adapter));
      expect(await failureOf(empty.upload(photo)), RxFailure.unavailable);
      expect(adapter.requests, isEmpty);
    });
  });

  group('status', () {
    test('asks for the patient\'s photos with the patient\'s sign-in, and reads them', () async {
      reply = (_) => jsonReply(200, [
        {'id': 41, 'uploaded_at': '2026-12-26T10:02:11+05:30', 'state': 'received', 'note': null, 'active': false},
      ]);
      final status = await api.status();

      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, 'http://test/api/v1/rx/patient/prescriptions');
      expect(request.headers['Authorization'], 'Bearer token-1');
      expect(status.approved, isFalse);
      expect(status.latest!.id, 41);
      expect(status.latest!.state, RxPhotoState.received);
    });

    test('a full list without the plan: the plan says whether one is approved', () async {
      final full = [
        for (var i = 0; i < RxStatus.listLimit; i++) {'id': 100 - i, 'state': 'received', 'active': false},
      ];
      Object plan = {'prescription_id': 12, 'medicines': <Object>[]};
      reply = (request) => request.path.endsWith('/plan') ? jsonReply(200, plan) : jsonReply(200, full);

      final approved = await api.status();
      expect(adapter.requests.map((r) => r.path), [
        'http://test/api/v1/rx/patient/prescriptions',
        'http://test/api/v1/rx/patient/plan',
      ]);
      expect(adapter.requests.last.headers['Authorization'], 'Bearer token-1');
      expect(approved.approved, isTrue);
      expect(approved.photos, hasLength(RxStatus.listLimit));

      plan = {'medicines': <Object>[], 'as_needed': <Object>[], 'followups': <Object>[], 'times': <String, Object>{}};
      expect((await api.status()).approved, isFalse, reason: 'no prescription_id: nothing approved');

      plan = ['not', 'a', 'plan'];
      expect(await failureOf(api.status()), RxFailure.unavailable);
    });

    test('a short list or one with the plan needs no second call', () async {
      reply = (_) => jsonReply(200, [
        {'id': 41, 'state': 'checked', 'active': true},
      ]);
      expect((await api.status()).approved, isTrue);
      expect(adapter.requests, hasLength(1));
    });

    test('an unexpected answer or a server error is "unavailable"', () async {
      reply = (_) => jsonReply(200, {'uploads': <Object>[]});
      expect(await failureOf(api.status()), RxFailure.unavailable);
      reply = (_) => jsonReply(500, {});
      expect(await failureOf(api.status()), RxFailure.unavailable);
      reply = (_) => jsonReply(404, {'detail': 'Not Found'});
      expect(await failureOf(api.status()), RxFailure.unavailable, reason: 'the reader switched off');
    });

    test('no connection is "network"', () async {
      reply = (_) => throw DioException.connectionError(requestOptions: RequestOptions(), reason: 'offline');
      expect(await failureOf(api.status()), RxFailure.network);
    });
  });
}
