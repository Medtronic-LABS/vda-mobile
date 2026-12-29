import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

import '../medicines_samples.dart';

void main() {
  group('MedicinePlan.fromJson', () {
    test('reads every field the app uses', () {
      final plan = MedicinePlan.fromJson(planJson());
      expect(plan.prescriptionId, 12);
      expect(plan.approved, isTrue);
      expect(plan.medicines.map((m) => m.name), ['Amlodipine', 'Metformin', 'Vitamin D3']);

      final metformin = plan.medicines[1];
      expect(metformin.lineId, 2);
      expect(metformin.strength, '500 mg');
      expect(metformin.slots, {DoseSlot.morning: 1.0, DoseSlot.night: 0.5}, reason: 'a zero amount is no dose');
      expect(metformin.unit, 'tablet');
      expect(metformin.until, '2027-01-26');
      expect(metformin.food, 'after');
      expect(metformin.weekly, isFalse);
      expect(plan.medicines[2].weekly, isTrue);
      expect(plan.medicines[2].slots, {DoseSlot.any: 1.0});

      expect(plan.asNeeded.single.name, 'Paracetamol');
      expect(plan.asNeeded.single.slots, isEmpty);
      expect(plan.followups.map((f) => (f.id, f.isTest, f.dueDate, f.text)), [
        (7, false, '2027-01-10', 'Review after 14 days'),
        (8, true, '2027-01-08', 'FBS'),
      ]);
      expect(plan.times, {
        DoseSlot.morning: '07:30',
        DoseSlot.afternoon: '14:00',
        DoseSlot.night: '21:00',
        DoseSlot.any: '09:00',
      });
      expect(plan.timesChosen, {DoseSlot.morning});
      expect(plan.usedSlots, [DoseSlot.morning, DoseSlot.night, DoseSlot.any]);
    });

    test('the empty answer before any approval is a plan with nothing in it', () {
      final plan = MedicinePlan.fromJson({
        'medicines': <Object>[],
        'as_needed': <Object>[],
        'followups': <Object>[],
        'times': {},
      });
      expect(plan.approved, isFalse);
      expect(plan.medicines, isEmpty);
      expect(plan.usedSlots, isEmpty);
    });

    test('lines and values this app cannot read are left out, not guessed', () {
      final plan = MedicinePlan.fromJson({
        'prescription_id': '12',
        'medicines': [
          {'name': 'no line id'},
          {'line_id': 5, 'name': '   '},
          'not a map',
          {
            'line_id': 6,
            'name': ' Telmisartan ',
            'strength': '',
            'slots': {'evening': 1, 'morning': '1'},
            'until': '26/01/2027',
          },
        ],
        'followups': [
          {'id': 9, 'kind': 'visit', 'due_date': 'soon'},
        ],
        'times': {'morning': '8:00', 'night': '25:00', 'afternoon': '13:30', 'lunch': '12:00'},
        'times_chosen': ['night', 'later'],
      });
      expect(plan.prescriptionId, 12);
      final medicine = plan.medicines.single;
      expect(medicine.name, 'Telmisartan');
      expect(medicine.strength, isNull);
      expect(medicine.slots, {DoseSlot.morning: 1.0});
      expect(medicine.until, isNull);
      expect(plan.followups, isEmpty);
      expect(plan.times, {DoseSlot.afternoon: '13:30'});
      expect(plan.timesChosen, {DoseSlot.night});
    });

    test('an answer without a medicines list is not a plan', () {
      expect(() => MedicinePlan.fromJson({'prescription_id': 1}), throwsFormatException);
      expect(() => MedicinePlan.fromJson(['medicines']), throwsFormatException);
      expect(() => MedicinePlan.fromJson(null), throwsFormatException);
    });
  });

  group('MedicinesToday.fromJson', () {
    test('reads the doses, the visit cards and needs_times', () {
      final today = MedicinesToday.fromJson({
        'day': '2026-12-28',
        'doses': [
          doseJson('morning', response: 'taken'),
          {...doseJson('night', time: '21:00'), 'line_id': 2, 'name': 'Metformin', 'amount': 0.5, 'food': 'after'},
        ],
        'visits': [
          {'id': 7, 'kind': 'visit', 'text': 'Review', 'due_date': '2026-12-27', 'ask_if_done': true},
        ],
        'needs_times': true,
      });
      expect(today.day, '2026-12-28');
      expect(today.needsTimes, isTrue);
      expect(today.doses.first.response, DoseResponse.taken);
      final night = today.doses.last;
      expect(
        (night.lineId, night.slot, night.time, night.amount, night.food),
        (2, DoseSlot.night, '21:00', 0.5, 'after'),
      );
      expect(today.visits.single.askIfDone, isTrue);
      expect(today.visits.single.isTest, isFalse);
    });

    test('a dose with an unknown time of day or a bad time is left out', () {
      final today = MedicinesToday.fromJson({
        'day': '2026-12-28',
        'doses': [doseJson('evening'), doseJson('morning', time: '8 AM'), doseJson('night', time: '21:00')],
      });
      expect(today.doses.single.slot, DoseSlot.night);
    });

    test('an answer without a day or a doses list is not a Today view', () {
      expect(() => MedicinesToday.fromJson({'doses': <Object>[]}), throwsFormatException);
      expect(() => MedicinesToday.fromJson({'day': '28-12-2026', 'doses': <Object>[]}), throwsFormatException);
      expect(() => MedicinesToday.fromJson({'day': '2026-12-28'}), throwsFormatException);
    });
  });

  group('the times of day today', () {
    TodayDose dose(DoseSlot slot, String time, {DoseResponse? response, bool due = false, int line = 1}) =>
        TodayDose(lineId: line, name: 'M$line', slot: slot, time: time, response: response, dueNow: due);

    test('doses are grouped per time of day, in time order (a chosen time can move "any" first)', () {
      final today = MedicinesToday(
        day: '2026-12-28',
        doses: [
          dose(DoseSlot.night, '21:00'),
          dose(DoseSlot.morning, '08:00'),
          dose(DoseSlot.morning, '08:00', line: 2),
          dose(DoseSlot.any, '07:00', line: 3),
        ],
      );
      expect(today.slots.map((s) => (s.slot, s.time, s.doses.length)), [
        (DoseSlot.any, '07:00', 1),
        (DoseSlot.morning, '08:00', 2),
        (DoseSlot.night, '21:00', 1),
      ]);
    });

    test('a time is taken only when every medicine is; otherwise "not taken" beats "later"', () {
      TodaySlot slot(List<DoseResponse?> responses) => TodaySlot(
        slot: DoseSlot.morning,
        time: '08:00',
        doses: [for (final r in responses) dose(DoseSlot.morning, '08:00', response: r)],
      );
      expect(slot([DoseResponse.taken, DoseResponse.taken]).response, DoseResponse.taken);
      expect(slot([DoseResponse.taken, DoseResponse.taken]).taken, isTrue);
      expect(slot([DoseResponse.taken, null]).taken, isFalse);
      expect(slot([DoseResponse.later, DoseResponse.notTaken]).response, DoseResponse.notTaken);
      expect(slot([DoseResponse.later, null]).response, DoseResponse.later);
      expect(slot([null, null]).response, isNull);
    });

    test('due now while any medicine is due and the time is not all taken', () {
      final due = TodaySlot(slot: DoseSlot.morning, time: '08:00', doses: [dose(DoseSlot.morning, '08:00', due: true)]);
      final notYet = TodaySlot(slot: DoseSlot.night, time: '21:00', doses: [dose(DoseSlot.night, '21:00')]);
      expect(due.dueNow, isTrue);
      expect(notYet.dueNow, isFalse);
    });

    test('a test card goes once its date has passed; a visit card stays until answered', () {
      const today = MedicinesToday(
        day: '2026-12-28',
        visits: [
          TodayVisit(id: 1, isTest: true, dueDate: '2026-12-27'),
          TodayVisit(id: 2, isTest: true, dueDate: '2026-12-28'),
          TodayVisit(id: 3, isTest: false, dueDate: '2026-12-20', askIfDone: true),
          TodayVisit(id: 4, isTest: true, dueDate: '2026-12-30'),
        ],
      );
      expect(today.shownVisits.map((v) => v.id), [2, 3, 4]);
    });
  });

  test('DoseSlot and DoseResponse use the server\'s names', () {
    expect(DoseSlot.values.map((s) => s.wire), ['morning', 'afternoon', 'night', 'any']);
    expect(DoseResponse.values.map((r) => r.wire), ['taken', 'not_taken', 'later']);
    expect(DoseSlot.parse('evening'), isNull);
    expect(DoseResponse.parse('not_taken'), DoseResponse.notTaken);
  });
}
