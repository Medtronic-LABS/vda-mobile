/// The patient's medicines as the backend's prescription module sends them (`/api/v1/rx/patient/plan` and
/// `/today`, `rx/notify.py` and `rx/reminders.py`). The plan comes only from a prescription the ANM approved; the
/// app never changes it, it only records the patient's answers and chosen reminder times.
library;

/// A time of day of the plan. `any` is a medicine once a day at no set time (a weekly medicine, say).
enum DoseSlot {
  morning('morning'),
  afternoon('afternoon'),
  night('night'),
  any('any');

  const DoseSlot(this.wire);

  /// The name the server uses.
  final String wire;

  /// Null for a time of day this app version does not know.
  static DoseSlot? parse(Object? value) {
    for (final slot in values) {
      if (slot.wire == value) return slot;
    }
    return null;
  }
}

/// The patient's answer for a time of day.
enum DoseResponse {
  taken('taken'),
  notTaken('not_taken'),
  later('later');

  const DoseResponse(this.wire);

  final String wire;

  static DoseResponse? parse(Object? value) {
    for (final response in values) {
      if (response.wire == value) return response;
    }
    return null;
  }
}

/// One medicine of the plan.
class PlanMedicine {
  const PlanMedicine({
    required this.lineId,
    required this.name,
    this.strength,
    this.slots = const {},
    this.unit,
    this.until,
    this.food,
    this.weekly = false,
  });

  final int lineId;
  final String name;
  final String? strength;

  /// How much at each time of day, in [unit]s (0.5 = half a tablet). Empty for a medicine taken only when needed.
  final Map<DoseSlot, double> slots;

  /// tablet, ml, puff, drop, application, rinse, tsp, unit, other, or null.
  final String? unit;

  /// The last day ("YYYY-MM-DD"); null = until the next prescription.
  final String? until;

  /// before, after, with, before_breakfast, or null.
  final String? food;

  /// Once a week, on the weekday the plan started (`"once a week"` in the line's notes).
  final bool weekly;

  static PlanMedicine? _parse(Object? json) {
    if (json is! Map) return null;
    final lineId = _int(json['line_id']);
    final name = _text(json['name']);
    if (lineId == null || name == null) return null;
    final rawSlots = json['slots'];
    final notes = json['notes'];
    return PlanMedicine(
      lineId: lineId,
      name: name,
      strength: _text(json['strength']),
      slots: {
        if (rawSlots is Map)
          for (final MapEntry(:key, :value) in rawSlots.entries)
            if ((DoseSlot.parse(key), _amount(value)) case (final DoseSlot slot, final double amount) when amount > 0)
              slot: amount,
      },
      unit: _text(json['dose_unit']),
      until: _day(json['until']),
      food: _text(json['food']),
      weekly: notes is List && notes.contains('once a week'),
    );
  }
}

/// A doctor visit or a test the prescription asks for, with its date.
class PlanFollowup {
  const PlanFollowup({required this.id, required this.isTest, required this.dueDate, this.text});

  final int id;

  /// A test (`kind` "test"); otherwise a doctor visit.
  final bool isTest;

  /// "YYYY-MM-DD".
  final String dueDate;

  /// The words on the card, as written (may be English or Hindi).
  final String? text;

  static PlanFollowup? _parse(Object? json) {
    if (json is! Map) return null;
    final id = _int(json['id']);
    final dueDate = _day(json['due_date']);
    if (id == null || dueDate == null) return null;
    return PlanFollowup(id: id, isTest: json['kind'] == 'test', dueDate: dueDate, text: _text(json['text']));
  }
}

/// `GET /rx/patient/plan`: the newest approved prescription as the app shows it, and the reminder times.
class MedicinePlan {
  const MedicinePlan({
    this.prescriptionId,
    this.medicines = const [],
    this.asNeeded = const [],
    this.followups = const [],
    this.times = const {},
    this.timesChosen = const {},
  });

  /// Null when no prescription is approved yet.
  final int? prescriptionId;

  /// Medicines with times of day (reminders come for these).
  final List<PlanMedicine> medicines;

  /// Medicines taken only when needed (no reminder).
  final List<PlanMedicine> asNeeded;

  /// Visits and tests with a date.
  final List<PlanFollowup> followups;

  /// The reminder time of each time of day ("HH:MM"): the patient's own, else the default.
  final Map<DoseSlot, String> times;

  /// The times of day whose time the patient chose.
  final Set<DoseSlot> timesChosen;

  bool get approved => prescriptionId != null;

  /// The times of day that have medicines, in the day's order.
  List<DoseSlot> get usedSlots => [
    for (final slot in DoseSlot.values)
      if (medicines.any((medicine) => medicine.slots.containsKey(slot))) slot,
  ];

  /// Throws [FormatException] when the answer is not a plan.
  factory MedicinePlan.fromJson(Object? json) {
    if (json is! Map || json['medicines'] is! List) throw const FormatException('Unexpected answer to the plan');
    final rawTimes = json['times'];
    final chosen = json['times_chosen'];
    return MedicinePlan(
      prescriptionId: _int(json['prescription_id']),
      medicines: [for (final item in json['medicines'] as List) ?PlanMedicine._parse(item)],
      asNeeded: [
        if (json['as_needed'] case final List items)
          for (final item in items) ?PlanMedicine._parse(item),
      ],
      followups: [
        if (json['followups'] case final List items)
          for (final item in items) ?PlanFollowup._parse(item),
      ],
      times: {
        if (rawTimes is Map)
          for (final MapEntry(:key, :value) in rawTimes.entries)
            if ((DoseSlot.parse(key), _clock(value)) case (final DoseSlot slot, final String time)) slot: time,
      },
      timesChosen: {
        if (chosen is List)
          for (final item in chosen) ?DoseSlot.parse(item),
      },
    );
  }
}

/// One medicine due today at one time of day, with the patient's answer.
class TodayDose {
  const TodayDose({
    required this.lineId,
    required this.name,
    required this.slot,
    required this.time,
    this.strength,
    this.amount = 1,
    this.unit,
    this.food,
    this.response,
    this.laterCount = 0,
    this.dueNow = false,
  });

  final int lineId;
  final String name;
  final String? strength;
  final DoseSlot slot;

  /// "HH:MM", India time.
  final String time;
  final double amount;
  final String? unit;
  final String? food;
  final DoseResponse? response;

  /// How many times "Later" or "Not taken" was answered today.
  final int laterCount;

  /// Its time has come and it is not taken yet (the server stops asking after the last reminder).
  final bool dueNow;

  static TodayDose? _parse(Object? json) {
    if (json is! Map) return null;
    final lineId = _int(json['line_id']);
    final name = _text(json['name']);
    final slot = DoseSlot.parse(json['slot']);
    final time = _clock(json['time']);
    if (lineId == null || name == null || slot == null || time == null) return null;
    return TodayDose(
      lineId: lineId,
      name: name,
      strength: _text(json['strength']),
      slot: slot,
      time: time,
      amount: _amount(json['amount']) ?? 1,
      unit: _text(json['unit']),
      food: _text(json['food']),
      response: DoseResponse.parse(json['response']),
      laterCount: _int(json['later_count']) ?? 0,
      dueNow: json['due_now'] == true,
    );
  }
}

/// The medicines of one time of day today: one answer covers them all (`POST /rx/patient/dose/slot`).
class TodaySlot {
  const TodaySlot({required this.slot, required this.time, required this.doses});

  final DoseSlot slot;
  final String time;
  final List<TodayDose> doses;

  /// Every medicine of this time is taken.
  bool get taken => doses.every((dose) => dose.response == DoseResponse.taken);

  /// The patient's answer for the whole time of day: taken only when all are; otherwise the newest kind of answer.
  DoseResponse? get response {
    if (taken) return DoseResponse.taken;
    if (doses.any((dose) => dose.response == DoseResponse.notTaken)) return DoseResponse.notTaken;
    if (doses.any((dose) => dose.response == DoseResponse.later)) return DoseResponse.later;
    return null;
  }

  bool get dueNow => !taken && doses.any((dose) => dose.dueNow);
}

/// A visit or test card on the Today screen (from 2 days before its date).
class TodayVisit {
  const TodayVisit({required this.id, required this.isTest, required this.dueDate, this.text, this.askIfDone = false});

  final int id;
  final bool isTest;

  /// "YYYY-MM-DD".
  final String dueDate;
  final String? text;

  /// The visit date has passed: ask "Did you go?" (doctor visits only).
  final bool askIfDone;

  static TodayVisit? _parse(Object? json) {
    if (json is! Map) return null;
    final id = _int(json['id']);
    final dueDate = _day(json['due_date']);
    if (id == null || dueDate == null) return null;
    return TodayVisit(
      id: id,
      isTest: json['kind'] == 'test',
      dueDate: dueDate,
      text: _text(json['text']),
      askIfDone: json['ask_if_done'] == true,
    );
  }
}

/// `GET /rx/patient/today`: today's medicines per time of day with the patient's answers, and visit / test cards.
class MedicinesToday {
  const MedicinesToday({required this.day, this.doses = const [], this.visits = const [], this.needsTimes = false});

  /// Today in India, "YYYY-MM-DD", as the server says (the day sent back with an answer).
  final String day;

  /// In time order.
  final List<TodayDose> doses;
  final List<TodayVisit> visits;

  /// Some time of day is still on its default time: offer to choose the times.
  final bool needsTimes;

  /// The doses grouped by time of day, in time order.
  List<TodaySlot> get slots {
    final grouped = <DoseSlot, List<TodayDose>>{};
    for (final dose in doses) {
      grouped.putIfAbsent(dose.slot, () => []).add(dose);
    }
    final slots = [
      for (final MapEntry(key: slot, value: doses) in grouped.entries)
        TodaySlot(slot: slot, time: doses.first.time, doses: doses),
    ];
    slots.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      return byTime != 0 ? byTime : a.slot.index.compareTo(b.slot.index);
    });
    return slots;
  }

  /// The cards to show: a test card goes once its date has passed (there is nothing to answer for a test; agreed
  /// 28 Dec 2026), a visit card stays until "Did you go?" is answered.
  List<TodayVisit> get shownVisits => [
    for (final visit in visits)
      if (!(visit.isTest && day.compareTo(visit.dueDate) > 0)) visit,
  ];

  /// Throws [FormatException] when the answer is not a Today view.
  factory MedicinesToday.fromJson(Object? json) {
    final day = json is Map ? _day(json['day']) : null;
    if (json is! Map || day == null || json['doses'] is! List) {
      throw const FormatException('Unexpected answer to today\'s medicines');
    }
    return MedicinesToday(
      day: day,
      doses: [for (final item in json['doses'] as List) ?TodayDose._parse(item)],
      visits: [
        if (json['visits'] case final List items)
          for (final item in items) ?TodayVisit._parse(item),
      ],
      needsTimes: json['needs_times'] == true,
    );
  }
}

int? _int(Object? value) => switch (value) {
  final int n => n,
  final String s => int.tryParse(s),
  _ => null,
};

double? _amount(Object? value) => switch (value) {
  final num n => n.toDouble(),
  final String s => double.tryParse(s),
  _ => null,
};

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

final _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _clockPattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// "YYYY-MM-DD", or null.
String? _day(Object? value) => value is String && _dayPattern.hasMatch(value) ? value : null;

/// "HH:MM" (24 hours), or null.
String? _clock(Object? value) => value is String && _clockPattern.hasMatch(value) ? value : null;
