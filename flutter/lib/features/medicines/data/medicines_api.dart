import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

/// Why a medicines call failed, each with its own message for the patient.
enum MedicinesFailure {
  /// No connection, or the call timed out.
  network,

  /// The server refused the answer (HTTP 400: a day that can no longer be answered, a wrong time).
  refused,

  /// Nothing to answer any more (HTTP 404: the plan changed, or the prescription module is off).
  gone,

  /// The sign-in was not accepted (the app goes back to the sign-in screen by itself).
  signIn,

  /// A server error or an answer this app cannot read.
  unavailable,
}

class MedicinesException implements Exception {
  const MedicinesException(this.failure, {this.status = 0});

  final MedicinesFailure failure;

  /// The HTTP status, or 0 when there was no answer.
  final int status;

  static MedicinesFailure failureForStatus(int status) => switch (status) {
    0 => MedicinesFailure.network,
    400 || 422 => MedicinesFailure.refused,
    401 || 403 => MedicinesFailure.signIn,
    404 => MedicinesFailure.gone,
    _ => MedicinesFailure.unavailable,
  };

  @override
  String toString() => 'MedicinesException(${failure.name}, $status)';
}

/// The patient's medicine calls to the backend's prescription module, with the patient's sign-in
/// (`/api/v1/rx/patient/...`, Akash's patient app API reference, 28 Dec 2026).
class MedicinesApi {
  MedicinesApi(this._client);

  final ApiClient _client;

  static const planPath = '/api/v1/rx/patient/plan';
  static const todayPath = '/api/v1/rx/patient/today';
  static const doseSlotPath = '/api/v1/rx/patient/dose/slot';
  static const reminderTimesPath = '/api/v1/rx/patient/reminder-times';
  static const visitPath = '/api/v1/rx/patient/visit';

  /// The current plan (empty, with no prescription id, until a prescription is approved).
  Future<MedicinePlan> plan() async => _read(await _send('GET', planPath), MedicinePlan.fromJson);

  /// Today's medicines with the patient's answers, and the visit / test cards.
  Future<MedicinesToday> today() async => _read(await _send('GET', todayPath), MedicinesToday.fromJson);

  /// One answer for every medicine of a time of day. [notificationId] is new for each tap (the server ignores a
  /// repeat of the same id, so a double tap or a retry is counted once).
  Future<void> answerSlot({
    required String day,
    required DoseSlot slot,
    required DoseResponse response,
    required String notificationId,
  }) async {
    await _send(
      'POST',
      doseSlotPath,
      body: {'day': day, 'slot': slot.wire, 'response': response.wire, 'notification_id': notificationId},
    );
  }

  /// The patient's reminder times ("HH:MM", 24 hours); only the times of day sent change.
  Future<void> saveReminderTimes(Map<DoseSlot, String> times) async {
    await _send(
      'POST',
      reminderTimesPath,
      body: {
        'times': {for (final MapEntry(key: slot, value: time) in times.entries) slot.wire: time},
      },
    );
  }

  /// "Did you go for your doctor visit?"
  Future<void> answerVisit(int followupId, {required bool visited}) async {
    await _send('POST', visitPath, body: {'followup_id': followupId, 'visited': visited});
  }

  T _read<T>(ApiResponse response, T Function(Object? json) parse) {
    try {
      return parse(response.data);
    } on FormatException {
      throw MedicinesException(MedicinesFailure.unavailable, status: response.status);
    }
  }

  Future<ApiResponse> _send(String method, String path, {Map<String, Object?>? body}) async {
    if (!_client.isConfigured) throw const MedicinesException(MedicinesFailure.unavailable);
    final ApiResponse response;
    try {
      response = await _client.send(method, '${_client.baseUrl}$path', headers: _client.jsonHeaders(), body: body);
    } on VdaApiError catch (error) {
      // No connection or a timeout, or the account changed while the call waited.
      throw MedicinesException(
        error.code?.startsWith('AUTH_') == true ? MedicinesFailure.signIn : MedicinesFailure.network,
      );
    }
    if (!response.ok) {
      throw MedicinesException(MedicinesException.failureForStatus(response.status), status: response.status);
    }
    return response;
  }
}
