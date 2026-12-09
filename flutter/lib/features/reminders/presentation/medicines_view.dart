import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';

/// NEW DESIGN helpers for the Medicines tab (not in the PWA; see parity/design_deviations.md). They only decide
/// what to show; the reminder rules stay in the reminder engine.

enum DosePeriod { morning, afternoon, evening, night }

/// The part of the day for a "HH:MM" time: morning 04:00-11:59, afternoon 12:00-15:59, evening 16:00-19:59,
/// night 20:00-03:59 (Gaps 4 row 28). Null when the time cannot be read.
DosePeriod? dosePeriodOf(String time) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time);
  final hour = match == null ? null : int.parse(match.group(1)!);
  if (hour == null || hour > 23) return null;
  if (hour >= 4 && hour < 12) return DosePeriod.morning;
  if (hour >= 12 && hour < 16) return DosePeriod.afternoon;
  if (hour >= 16 && hour < 20) return DosePeriod.evening;
  return DosePeriod.night;
}

/// "8:00" in Hindi (the period word says the part of the day), "8:00 AM" in English. The stored "HH:MM" when it
/// cannot be read.
String clockText(String time, {required bool hi}) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time);
  if (match == null) return time;
  final hour = int.parse(match.group(1)!);
  if (hour > 23) return time;
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  final text = '$hour12:${match.group(2)}';
  return hi ? text : '$text ${hour < 12 ? 'AM' : 'PM'}';
}

/// The time now in India as "HH:MM" (India has no daylight saving time).
String indiaClockTime(DateTime now) {
  final india = now.toUtc().add(const Duration(hours: 5, minutes: 30));
  return '${india.hour.toString().padLeft(2, '0')}:${india.minute.toString().padLeft(2, '0')}';
}

/// The next dose today: the earliest time at or after [nowClock] of a reminder that is on, with no Taken or Not
/// taken saved yet. Null when there is none.
({LocalMedicineReminder reminder, String time})? nextDoseOf(MedicineReminderSnapshot snapshot, String nowClock) {
  ({LocalMedicineReminder reminder, String time})? next;
  for (final reminder in snapshot.reminders) {
    if (!reminder.active) continue;
    for (final time in reminder.times) {
      if (snapshot.todayOutcomeByKey['${reminder.id}:$time'] != null) continue;
      if (time.compareTo(nowClock) < 0) continue;
      if (next == null || time.compareTo(next.time) < 0) next = (reminder: reminder, time: time);
    }
  }
  return next;
}

enum WeekDayState {
  /// No dose was due.
  none,

  /// Every dose was taken.
  full,

  /// Some doses were taken.
  partial,

  /// Doses were due and none was taken (a past day).
  missed,

  /// Today, not finished yet.
  open,
}

WeekDayState weekDayState(DayAdherence day, {required bool isToday}) {
  if (day.scheduled == 0) return WeekDayState.none;
  if (day.taken >= day.scheduled) return WeekDayState.full;
  if (isToday) return WeekDayState.open;
  return day.taken > 0 ? WeekDayState.partial : WeekDayState.missed;
}

/// 1 = Monday ... 7 = Sunday for an India date key "YYYY-MM-DD".
int weekdayOfDateKey(String dateKey) {
  final parts = dateKey.split('-').map(int.parse).toList();
  return DateTime.utc(parts[0], parts[1], parts[2]).weekday;
}
