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
    test('asks the reader with the app login and reads the photos and approval', () async {
      reply = (_) => jsonReply(200, {
        'ok': true,
        'approved': false,
        'uploads': [
          {'id': 41, 'at': '2026-12-26T10:02:11+05:30', 'state': 'received'},
        ],
      });
      final status = await api.status();

      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, 'http://test/api/v1/rx/link');
      expect(request.headers['Authorization'], 'Bearer token-1');
      expect(status.approved, isFalse);
      expect(status.latest!.id, 41);
      expect(status.latest!.state, RxPhotoState.received);
    });

    test('an unexpected answer or a server error is "unavailable"', () async {
      reply = (_) => jsonReply(200, {'ok': true});
      expect(await failureOf(api.status()), RxFailure.unavailable);
      reply = (_) => jsonReply(500, {});
      expect(await failureOf(api.status()), RxFailure.unavailable);
    });
  });
}
