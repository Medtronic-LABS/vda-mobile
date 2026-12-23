import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

/// Whether a service is open now, and when it opens next, from the days and times of Dr. Garima's list (23 Dec 2026),
/// on the phone's own clock. Not in the PWA.
///
/// - [openNow]: running now, until [OpenStatus.minute].
/// - [allDay]: day and night, every day (the SDH's labour room).
/// - [laterToday], [tomorrow], [later]: opens next on [OpenStatus.day] at [OpenStatus.minute].
/// - [unknown]: her list gives no time, or no days: the app says nothing it cannot back ("call before you go").
enum OpenKind { openNow, allDay, laterToday, tomorrow, later, unknown }

class OpenStatus {
  const OpenStatus(this.kind, {this.day, this.minute});

  static const unknown = OpenStatus(OpenKind.unknown);

  final OpenKind kind;

  /// The weekday it opens next (1 = Monday), for [OpenKind.later].
  final int? day;

  /// [OpenKind.openNow]: when it closes; [laterToday], [tomorrow], [later]: when it opens. Minutes after midnight.
  final int? minute;

  /// Open, or opens, today.
  bool get today => kind == OpenKind.openNow || kind == OpenKind.allDay || kind == OpenKind.laterToday;

  /// Open right now.
  bool get open => kind == OpenKind.openNow || kind == OpenKind.allDay;
}

/// The status of a service with [times] at [now].
OpenStatus openStatus(List<ServiceSlot> times, DateTime now) {
  if (times.isEmpty) return OpenStatus.unknown;
  if (times.any((slot) => slot.allDay)) return const OpenStatus(OpenKind.allDay);
  final dated = [
    for (final slot in times)
      if (slot.days case final days? when days.isNotEmpty) (days: days, from: slot.from, to: slot.to),
  ];
  if (dated.isEmpty) return OpenStatus.unknown;
  final minute = now.hour * 60 + now.minute;
  final today = now.weekday;
  int? closes;
  for (final slot in dated) {
    if (slot.days.contains(today) && slot.from <= minute && minute < slot.to) {
      closes = closes == null || slot.to > closes ? slot.to : closes;
    }
  }
  if (closes != null) return OpenStatus(OpenKind.openNow, minute: closes);
  for (var ahead = 0; ahead <= 7; ahead++) {
    final day = (today - 1 + ahead) % 7 + 1;
    final starts = [
      for (final slot in dated)
        if (slot.days.contains(day) && (ahead > 0 || slot.from > minute)) slot.from,
    ]..sort();
    if (starts.isEmpty) continue;
    final kind = switch (ahead) {
      0 => OpenKind.laterToday,
      1 => OpenKind.tomorrow,
      _ => OpenKind.later,
    };
    return OpenStatus(kind, day: day, minute: starts.first);
  }
  return OpenStatus.unknown;
}

/// The words for times and statuses, in the patient's language.
class HoursTexts {
  const HoursTexts({required this.hi});

  final bool hi;

  static const _daysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _daysHi = ['सोमवार', 'मंगलवार', 'बुधवार', 'गुरुवार', 'शुक्रवार', 'शनिवार', 'रविवार'];

  /// "Tuesday", "मंगलवार".
  String day(int weekday) => (hi ? _daysHi : _daysEn)[(weekday - 1) % 7];

  /// A time of day: "2 PM", "8:30 AM"; "दोपहर 2 बजे", "सुबह 8:30 बजे".
  String clock(int minute) {
    final hour = (minute ~/ 60) % 24;
    final rest = minute % 60;
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final time = rest == 0 ? '$h12' : '$h12:${rest.toString().padLeft(2, '0')}';
    if (!hi) return '$time ${hour < 12 ? 'AM' : 'PM'}';
    final period = hour >= 4 && hour < 12
        ? 'सुबह'
        : hour >= 12 && hour < 16
        ? 'दोपहर'
        : hour >= 16 && hour < 19
        ? 'शाम'
        : 'रात';
    return '$period $time बजे';
  }

  /// The status in a few words, or null when not known: "Open now · till 1 PM", "Opens Tuesday 2 PM",
  /// "अभी खुला है · दोपहर 1 बजे तक", "मंगलवार दोपहर 2 बजे खुलेगा".
  String? status(OpenStatus status) {
    final minute = status.minute ?? 0;
    return switch (status.kind) {
      OpenKind.openNow => hi ? 'अभी खुला है · ${clock(minute)} तक' : 'Open now · till ${clock(minute)}',
      OpenKind.allDay => hi ? '24 घंटे खुला' : 'Open 24 hours',
      OpenKind.laterToday => hi ? 'आज ${clock(minute)} खुलेगा' : 'Opens today ${clock(minute)}',
      OpenKind.tomorrow => hi ? 'कल ${clock(minute)} खुलेगा' : 'Opens tomorrow ${clock(minute)}',
      OpenKind.later =>
        hi ? '${day(status.day ?? 1)} ${clock(minute)} खुलेगा' : 'Opens ${day(status.day ?? 1)} ${clock(minute)}',
      OpenKind.unknown => null,
    };
  }

  /// Said when her list gives no time for a service.
  String get askTime => hi ? 'समय के लिए फ़ोन करके पूछें' : 'Call to ask the time';
}
