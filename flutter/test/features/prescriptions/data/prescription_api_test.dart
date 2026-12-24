import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_api.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeHttpAdapter adapter;
  late PrescriptionApi api;
  late ResponseBody Function(RequestOptions request) reply;

  final photo = PrescriptionFile(bytes: Uint8List.fromList([1, 2, 3]), name: 'rx.jpg', mimeType: 'image/jpeg');

  setUp(() {
    reply = (_) => jsonReply(201, {'id': 'rec-1', 'extractionStatus': 'EXTRACTED'});
    adapter = FakeHttpAdapter((request) => reply(request));
    final client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
    api = PrescriptionApi(client);
  });

  group('upload (PWA api.ts:775-805)', () {
    test('sends one multipart part named file, with only the login header', () async {
      final record = await api.upload('s1', photo);

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, 'http://test/api/v1/sessions/s1/prescriptions');
      expect(request.headers['Authorization'], 'Bearer token-1');
      expect(request.headers.containsKey('Idempotency-Key'), isFalse);
      final form = request.data as FormData;
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.filename, 'rx.jpg');
      expect(form.files.single.value.contentType.toString(), 'image/jpeg');
      expect(record.id, 'rec-1');
    });

    test('KNOWN ISSUE #2 copied: a nested error shows "Upload failed with status 400"', () async {
      reply = (_) => jsonReply(400, {
        'error': {'code': 'UNSUPPORTED_FILE', 'message': 'Unsupported file type'},
      });
      expect(
        () => api.upload('s1', photo),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'Upload failed with status 400')),
      );
    });

    test('a top-level message is shown as it is', () async {
      reply = (_) => jsonReply(413, {'message': 'File too large'});
      expect(
        () => api.upload('s1', photo),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'File too large')),
      );
    });
  });

  group('status check (PWA api.ts:864-871)', () {
    test('GETs the encoded session path and reads the plain reply', () async {
      reply = (_) => jsonReply(200, {
        'activePlan': null,
        'latestSubmission': {
          'id': 'rec-1',
          'extractionStatus': 'REVIEW_REQUIRED',
          'verificationStatus': 'UNVERIFIED',
          'updatedAt': '2026-12-07T10:00:00Z',
          'extractedDetails': {
            'medications': [
              {'name': 'Metformin', 'strength': '500 mg', 'frequency': 'BD', 'timing': null, 'uncertain': true},
            ],
            'investigations': [
              {'name': 'HbA1c', 'uncertain': false},
            ],
          },
        },
      });
      final state = await api.current('s 1');

      expect(adapter.requests.single.path, 'http://test/api/v1/sessions/s%201/prescriptions/current');
      expect(state.activePlan, isNull);
      final latest = state.latestSubmission!;
      expect(latest.id, 'rec-1');
      expect(latest.verificationStatus, 'UNVERIFIED');
      expect(latest.medications!.single.name, 'Metformin');
      expect(latest.medications!.single.uncertain, isTrue);
      expect(latest.investigations!.single.name, 'HbA1c');
    });

    test('also accepts the reply wrapped in data, like the PWA', () async {
      reply = (_) => jsonReply(200, {
        'data': {
          'activePlan': {'id': 'plan-1', 'verificationStatus': 'VERIFIED', 'activePlan': true},
          'latestSubmission': null,
        },
      });
      final state = await api.current('s1');
      expect(state.activePlan?.id, 'plan-1');
      expect(state.latestSubmission, isNull);
    });

    test('a failed check throws, so callers can ignore it like the PWA', () async {
      reply = (_) => jsonReply(500, {});
      expect(() => api.current('s1'), throwsA(isA<AppException>()));
    });
  });
}
