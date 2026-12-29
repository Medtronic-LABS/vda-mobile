// Server answers as `/rx/patient/plan` and `/today` send them, shared by the medicines tests.

/// A plan as `GET /rx/patient/plan` sends it (Akash's patient app API reference, 28 Dec 2026).
Map<String, Object?> planJson() => {
  'prescription_id': 12,
  'verified_on': '2026-12-27',
  'verified_at': '2026-12-27T10:15:00+05:30',
  'medicines': [
    {
      'line_id': 1,
      'name': 'Amlodipine',
      'strength': '5 mg',
      'written': 'Tab Amlodipine 5mg OD',
      'slots': {'morning': 1},
      'dose_unit': 'tablet',
      'days': null,
      'until': null,
      'food': null,
      'notes': <String>[],
    },
    {
      'line_id': 2,
      'name': 'Metformin',
      'strength': '500 mg',
      'slots': {'morning': 1, 'night': 0.5, 'afternoon': 0},
      'dose_unit': 'tablet',
      'days': 30,
      'until': '2027-01-26',
      'food': 'after',
      'notes': ['check sugar'],
    },
    {
      'line_id': 4,
      'name': 'Vitamin D3',
      'strength': '60000 IU',
      'slots': {'any': 1},
      'dose_unit': 'unit',
      'notes': ['once a week'],
    },
  ],
  'as_needed': [
    {'line_id': 3, 'name': 'Paracetamol', 'strength': '500 mg', 'slots': <String, Object>{}, 'dose_unit': 'tablet'},
  ],
  'followups': [
    {'id': 7, 'kind': 'visit', 'text': 'Review after 14 days', 'days': 14, 'due_date': '2027-01-10', 'visited': null},
    {'id': 8, 'kind': 'test', 'text': 'FBS', 'days': 12, 'due_date': '2027-01-08', 'visited': null},
  ],
  'times': {'morning': '07:30', 'afternoon': '14:00', 'night': '21:00', 'any': '09:00'},
  'times_chosen': ['morning'],
};

Map<String, Object?> doseJson(String slot, {String time = '08:00', Object? response, bool due = false}) => {
  'line_id': 1,
  'name': 'Amlodipine',
  'strength': '5 mg',
  'slot': slot,
  'amount': 1,
  'unit': 'tablet',
  'food': null,
  'time': time,
  'response': response,
  'later_count': 0,
  'due_now': due,
};
