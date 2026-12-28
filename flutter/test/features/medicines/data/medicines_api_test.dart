import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

import '../../../helpers/test_fakes.dart';
import '../medicines_samples.dart';

void main() {
  late FakeHttpAdapter adapter;
  late MedicinesApi api;
  late ResponseBody Function(RequestOptions request) reply;

  setUp(() {
    reply = (_) => jsonReply(200, {'ok': true, 'medicines': 2, 'repeat': false});
    adapter = FakeHttpAdapter((request) => reply(request));
    final client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
    api = MedicinesApi(client);
  });

  Future<MedicinesFailure> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on MedicinesException catch (error) {
      return error.failure;
    }
    fail('expected a MedicinesException');
  }

  Map<String, Object?> sentBody() => switch (adapter.requests.single.data) {
    final Map<String, Object?> map => map,
    final String text => jsonDecode(text) as Map<String, Object?>,
    final other => fail('unexpected body $other'),
  };

  test('plan: GET /rx/patient/plan with the patient sign-in', () async {
    reply = (_) => jsonReply(200, planJson());
    final plan = await api.plan();
    final request = adapter.requests.single;
    expect(request.method, 'GET');
    expect(request.uri.toString(), 'http://test/api/v1/rx/patient/plan');
    expect(request.headers['Authorization'], 'Bearer token-1');
    expect(plan.prescriptionId, 12);
  });

  test('today: GET /rx/patient/today', () async {
    reply = (_) => jsonReply(200, {
      'day': '2026-12-28',
      'doses': [doseJson('morning', due: true)],
      'visits': <Object>[],
      'needs_times': false,
    });
    final today = await api.today();
    expect(adapter.requests.single.uri.path, '/api/v1/rx/patient/today');
    expect(today.slots.single.dueNow, isTrue);
  });

  test('an answer for a time of day sends the day, the slot, the response and the tap id', () async {
    await api.answerSlot(
      day: '2026-12-28',
      slot: DoseSlot.night,
      response: DoseResponse.notTaken,
      notificationId: 'tap-1',
    );
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/api/v1/rx/patient/dose/slot');
    expect(sentBody(), {'day': '2026-12-28', 'slot': 'night', 'response': 'not_taken', 'notification_id': 'tap-1'});
  });

  test('reminder times are sent per time of day, 24-hour', () async {
    reply = (_) => jsonReply(200, {'ok': true});
    await api.saveReminderTimes({DoseSlot.morning: '07:30', DoseSlot.night: '21:30'});
    expect(adapter.requests.single.uri.path, '/api/v1/rx/patient/reminder-times');
    expect(sentBody(), {
      'times': {'morning': '07:30', 'night': '21:30'},
    });
  });

  test('a visit answer sends the follow-up id and yes or no', () async {
    reply = (_) => jsonReply(200, {'ok': true});
    await api.answerVisit(7, visited: false);
    expect(adapter.requests.single.uri.path, '/api/v1/rx/patient/visit');
    expect(sentBody(), {'followup_id': 7, 'visited': false});
  });

  group('failures', () {
    test('each HTTP status has its own failure', () async {
      for (final (status, failure) in [
        (400, MedicinesFailure.refused),
        (422, MedicinesFailure.refused),
        (404, MedicinesFailure.gone),
        (403, MedicinesFailure.signIn),
        (500, MedicinesFailure.unavailable),
        (503, MedicinesFailure.unavailable),
      ]) {
        reply = (_) => jsonReply(status, {'detail': 'x'});
        expect(
          await failureOf(
            api.answerSlot(
              day: '2026-12-28',
              slot: DoseSlot.morning,
              response: DoseResponse.taken,
              notificationId: 'n',
            ),
          ),
          failure,
          reason: 'HTTP $status',
        );
      }
    });

    test('no connection is "network"', () async {
      reply = (request) => throw DioException(requestOptions: request, type: DioExceptionType.connectionError);
      expect(await failureOf(api.today()), MedicinesFailure.network);
    });

    test('an answer that is not a plan or a Today view is "unavailable"', () async {
      reply = (_) => jsonReply(200, {'unexpected': true});
      expect(await failureOf(api.plan()), MedicinesFailure.unavailable);
      expect(await failureOf(api.today()), MedicinesFailure.unavailable);
    });

    test('with no server address nothing is sent', () async {
      final unconfigured = MedicinesApi(ApiClient(''));
      expect(await failureOf(unconfigured.plan()), MedicinesFailure.unavailable);
    });
  });
}
