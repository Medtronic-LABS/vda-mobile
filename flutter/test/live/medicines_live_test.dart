// Live check of the medicines on the backend's patient API (`/api/v1/rx/patient/...`) through the app's own code:
// the approved status, the plan, today's view, answers for a time of day, reminder times, a visit answer, and the
// chat's "which medicine is pending?" answer built from them.
//
// Needs a made-up test patient whose prescription an ANM has already approved, on a LOCAL backend (rx module on):
//   flutter test test/live/medicines_live_test.dart --dart-define=LIVE_BACKEND=http://127.0.0.1:8010 \
//     --dart-define=LIVE_PHONE=90000xxxxx --dart-define=LIVE_MPIN=....
// It changes that patient's answers for today and the reminder times. Never point it at the live server or use a
// real patient's details.
// ignore_for_file: avoid_print
@Tags(['live'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/medicines/application/medicine_questions.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_api.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

import '../helpers/test_fakes.dart';

const _backend = String.fromEnvironment('LIVE_BACKEND');
const _phone = String.fromEnvironment('LIVE_PHONE');
const _mpin = String.fromEnvironment('LIVE_MPIN');

void main() {
  late ApiClient client;
  late MedicinesApi medicines;
  var tap = 0;
  String newTapId() => 'live-${DateTime.now().microsecondsSinceEpoch}-${tap++}';

  setUpAll(() async {
    if (_backend.isEmpty) return;
    client = ApiClient(_backend);
    final auth = AuthService(api: AuthApi(client), client: client, storage: MemoryTokenStorage());
    await auth.login(_phone, _mpin);
    medicines = MedicinesApi(client);
  });

  Future<MedicinesFailure> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on MedicinesException catch (error) {
      return error.failure;
    }
    fail('expected a MedicinesException');
  }

  const skip = _backend == '' || _phone == '' || _mpin == ''
      ? 'Set LIVE_BACKEND, LIVE_PHONE and LIVE_MPIN (a test patient with an approved prescription)'
      : false;

  test('live: the photo list says checked, and the patient is approved', () async {
    final status = await RxApi(client).status();
    expect(status.approved, isTrue);
    final active = status.photos.where((photo) => photo.active).toList();
    expect(active, hasLength(1));
    expect(active.single.state, RxPhotoState.checked);
    print('photos: ${status.photos.length}, active id ${active.single.id}');
  }, skip: skip);

  test('live: the plan has medicines with times of day, the reminder times and the follow-ups', () async {
    final plan = await medicines.plan();
    expect(plan.approved, isTrue);
    expect(plan.medicines, isNotEmpty);
    expect(plan.usedSlots, isNotEmpty);
    expect(plan.times.keys, containsAll(DoseSlot.values));
    for (final medicine in plan.medicines) {
      expect(medicine.slots, isNotEmpty, reason: medicine.name);
    }
    print(
      'plan ${plan.prescriptionId}: ${plan.medicines.map((m) => '${m.name} ${m.slots}').join('; ')}; '
      'as needed ${plan.asNeeded.length}; follow-ups ${plan.followups.length}; chosen ${plan.timesChosen}',
    );
  }, skip: skip);

  test('live: answers for a time of day: later, then taken; a repeat tap id counts once', () async {
    var today = await medicines.today();
    expect(today.day, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(today.slots, isNotEmpty);
    final slot = today.slots.first;
    print('today ${today.day}: ${today.slots.map((s) => '${s.slot.wire} ${s.time} due=${s.dueNow} ${s.response}')}');

    await medicines.answerSlot(
      day: today.day,
      slot: slot.slot,
      response: DoseResponse.later,
      notificationId: newTapId(),
    );
    today = await medicines.today();
    final afterLater = today.slots.firstWhere((s) => s.slot == slot.slot);
    expect(afterLater.response, DoseResponse.later);
    expect(afterLater.doses.first.laterCount, greaterThan(slot.doses.first.laterCount));

    final id = newTapId();
    await medicines.answerSlot(day: today.day, slot: slot.slot, response: DoseResponse.taken, notificationId: id);
    await medicines.answerSlot(day: today.day, slot: slot.slot, response: DoseResponse.taken, notificationId: id);
    today = await medicines.today();
    final afterTaken = today.slots.firstWhere((s) => s.slot == slot.slot);
    expect(afterTaken.taken, isTrue);
    expect(afterTaken.dueNow, isFalse);
  }, skip: skip);

  test('live: a day that can no longer be answered is refused; a time with no medicines is "gone"', () async {
    final today = await medicines.today();
    final day = DateTime.parse(today.day).subtract(const Duration(days: 3));
    final old = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    expect(
      await failureOf(
        medicines.answerSlot(
          day: old,
          slot: DoseSlot.morning,
          response: DoseResponse.taken,
          notificationId: newTapId(),
        ),
      ),
      MedicinesFailure.refused,
    );
    final plan = await medicines.plan();
    final unused = DoseSlot.values.where((slot) => !plan.usedSlots.contains(slot)).firstOrNull;
    if (unused != null) {
      expect(
        await failureOf(
          medicines.answerSlot(day: today.day, slot: unused, response: DoseResponse.taken, notificationId: newTapId()),
        ),
        MedicinesFailure.gone,
      );
    }
  }, skip: skip);

  test('live: chosen reminder times are saved and come back in the plan', () async {
    final before = await medicines.plan();
    final slot = before.usedSlots.first;
    final time = before.times[slot] == '07:30' ? '07:45' : '07:30';
    await medicines.saveReminderTimes({slot: time});
    final after = await medicines.plan();
    expect(after.times[slot], time);
    expect(after.timesChosen, contains(slot));
    final today = await medicines.today();
    expect(today.doses.where((dose) => dose.slot == slot).map((dose) => dose.time).toSet(), {time});
    print('times now: ${after.times}, chosen ${after.timesChosen}');
  }, skip: skip);

  test('live: a visit answer is accepted; another patient\'s or an unknown follow-up is "gone"', () async {
    final plan = await medicines.plan();
    final visit = plan.followups.where((followup) => !followup.isTest).firstOrNull;
    if (visit != null) await medicines.answerVisit(visit.id, visited: true);
    expect(await failureOf(medicines.answerVisit(987654, visited: true)), MedicinesFailure.gone);
  }, skip: skip);

  test('live: the chat\'s "pending" answer from the real plan and today', () async {
    final answer = answerMedicineQuestion(
      MedicineQuestion.pending,
      'Which medicine is pending today?',
      lang: 'en',
      plan: await medicines.plan(),
      today: await medicines.today(),
    );
    print('pending answer: $answer');
    expect(answer, anyOf(startsWith('Medicines left today:'), 'All of today\'s medicines are taken.'));
  }, skip: skip);
}
