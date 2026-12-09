import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';

// NEW DESIGN helpers for the Medicines tab (not in the PWA; see parity/design_deviations.md).
void main() {
  group('the part of the day for a dose time (Gaps 4 row 28)', () {
    test('morning 04:00-11:59, afternoon 12:00-15:59, evening 16:00-19:59, night 20:00-03:59', () {
      expect(
        {
          for (final time in ['03:59', '04:00', '11:59', '12:00', '14:00', '15:59', '16:00', '19:59', '20:00', '00:00'])
            time: dosePeriodOf(time),
        },
        {
          '03:59': DosePeriod.night,
          '04:00': DosePeriod.morning,
          '11:59': DosePeriod.morning,
          '12:00': DosePeriod.afternoon,
          '14:00': DosePeriod.afternoon,
          '15:59': DosePeriod.afternoon,
          '16:00': DosePeriod.evening,
          '19:59': DosePeriod.evening,
          '20:00': DosePeriod.night,
          '00:00': DosePeriod.night,
        },
      );
    });

    test('2 PM is the afternoon, not the night (the PWA says "रात", known issue #5)', () {
      expect(dosePeriodOf('14:00'), DosePeriod.afternoon);
    });

    test('a time that cannot be read has no part of the day', () {
      expect(dosePeriodOf(''), isNull);
      expect(dosePeriodOf('8 baje'), isNull);
      expect(dosePeriodOf('25:00'), isNull);
    });
  });

  test('clock text: 12-hour, with AM/PM in English only', () {
    expect(clockText('08:00', hi: true), '8:00');
    expect(clockText('21:30', hi: true), '9:30');
    expect(clockText('00:15', hi: true), '12:15');
    expect(clockText('12:00', hi: false), '12:00 PM');
    expect(clockText('00:15', hi: false), '12:15 AM');
    expect(clockText('oops', hi: true), 'oops');
  });

  test('the time in India', () {
    expect(indiaClockTime(DateTime.utc(2026, 12, 9, 4, 30)), '10:00');
    expect(indiaClockTime(DateTime.utc(2026, 12, 9, 20, 0)), '01:30');
  });

  group('the next dose', () {
    LocalMedicineReminder reminder(String id, List<String> times, {bool active = true}) =>
        LocalMedicineReminder.fromJson({
          'id': id,
          'prescriptionId': 'rec-1',
          'planRevision': 1,
          'medicineId': id,
          'medicineIndex': 0,
          'medicineName': id,
          'dosageText': '5 mg',
          'times': times,
          'startDate': '2026-12-09',
          'active': active,
          'confirmed': true,
          'notificationIds': <int>[],
          'createdAt': '2026-12-09T03:30:00.000Z',
        });

    test('is the earliest time from now on with nothing saved, of a reminder that is on', () {
      final snapshot = MedicineReminderSnapshot(
        reminders: [
          reminder('a', ['08:00', '21:00']),
          reminder('b', ['13:00']),
          reminder('off', ['11:00'], active: false),
        ],
        todayOutcomeByKey: const {'b:13:00': 'TAKEN'},
      );
      final next = nextDoseOf(snapshot, '10:00');
      expect(next?.reminder.id, 'a');
      expect(next?.time, '21:00');
    });

    test('a dose at this very minute counts; none left gives nothing', () {
      final snapshot = MedicineReminderSnapshot(
        reminders: [
          reminder('a', ['08:00']),
        ],
      );
      expect(nextDoseOf(snapshot, '08:00')?.time, '08:00');
      expect(nextDoseOf(snapshot, '08:01'), isNull);
    });
  });

  test('a day of the week strip', () {
    DayAdherence day(int scheduled, int taken) => DayAdherence(date: '2026-12-08', scheduled: scheduled, taken: taken);
    expect(weekDayState(day(0, 0), isToday: false), WeekDayState.none);
    expect(weekDayState(day(3, 3), isToday: false), WeekDayState.full);
    expect(weekDayState(day(3, 1), isToday: false), WeekDayState.partial);
    expect(weekDayState(day(3, 0), isToday: false), WeekDayState.missed);
    expect(weekDayState(day(3, 1), isToday: true), WeekDayState.open, reason: 'today is not over yet');
    expect(weekDayState(day(3, 3), isToday: true), WeekDayState.full);
  });

  test('weekday of an India date key: 9 Dec 2026 is a Wednesday', () {
    expect(weekdayOfDateKey('2026-12-09'), DateTime.wednesday);
    expect(weekdayOfDateKey('2026-12-13'), DateTime.sunday);
  });
}
