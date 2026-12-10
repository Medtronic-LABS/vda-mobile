import 'dart:convert';

import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_store_storage.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_rules.dart';
import 'package:uuid/uuid.dart';

const _reminderTitle = 'दवा लेने का समय';

/// A question written partly in Hindi or Hinglish gets a Hindi answer (:698).
final _hindiQuestion = RegExp(
  r'[\u0900-\u097f]|\b(?:meri|mera|maine|mujhe|kaunsi|dikhao|galti|kal)\b',
  caseSensitive: false,
);
final _yesterdayWord = RegExp(r'\b(?:yesterday|kal)\b|कल', caseSensitive: false);

/// The medicine reminder engine: saves prescriptions, reminders and dose records on the phone and schedules the
/// alarms. A copy of the PWA's `MedicineReminderService` (medicine-reminder.service.ts:394-1029), bugs included.
///
/// Each call reads the whole store, changes it and writes it back, as in the PWA. One difference that no patient
/// can see: calls run one after another here, so two quick taps can never overwrite each other's change.
class MedicineReminderService {
  MedicineReminderService({
    this._storage = const ReminderStoreStorage(),
    required this._notifications,
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? DateTime.now,
       _newId = newId ?? (() => const Uuid().v4());

  final ReminderStoreStorage _storage;
  final ReminderNotifications _notifications;
  final DateTime Function() _now;
  final String Function() _newId;
  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Reading and writing the store
  // ---------------------------------------------------------------------------------------------------------------

  /// Reads the store and makes old data safe (:401-538): an unverified prescription can never be active, and a
  /// reminder of a plan that is not verified and active is switched off and its alarms cancelled. Unreadable data
  /// counts as an empty store.
  Future<ReminderStore> _readStore() async {
    final stored = await _storage.read();
    if (stored == null || stored.isEmpty) return ReminderStore();
    try {
      final parsed = jsonDecode(stored);
      if (parsed is! Map<String, dynamic> || parsed['patients'] is! Map<String, dynamic>) return ReminderStore();
      var changed = false;
      final revoked = <int>[];
      final patients = parsed['patients'] as Map<String, dynamic>;
      for (final entry in patients.entries) {
        final patientId = entry.key;
        final patient = entry.value as Map<String, dynamic>;
        if (patient['prescriptions'] is! List) patient['prescriptions'] = <dynamic>[];
        if (patient['reminders'] is! List) patient['reminders'] = <dynamic>[];
        if (patient['events'] is! List) {
          patient['events'] = <dynamic>[];
          changed = true;
        }
        final prescriptions = patient['prescriptions'] as List;
        for (final item in prescriptions) {
          final prescription = item as Map<String, dynamic>;
          // Data from before worker verification existed has no proof of it: never make it an active plan.
          if (!_truthy(prescription['verificationStatus'])) {
            prescription['verificationStatus'] = 'UNVERIFIED';
            changed = true;
          }
          if (prescription['activePlan'] is! bool) {
            prescription['activePlan'] = false;
            changed = true;
          }
          final revision = prescription['planRevision'];
          if (!_isInteger(revision) || (revision as num) < 1) {
            prescription['planRevision'] = 1;
            changed = true;
          }
          final medicines = prescription['medicines'] as List? ?? const [];
          prescription['medicines'] = [
            for (var index = 0; index < medicines.length; index++)
              () {
                final medicine = medicines[index] as Map<String, dynamic>;
                final medicineIndex = medicine['medicineIndex'];
                if (_isInteger(medicineIndex) && (medicineIndex as num) >= 0) return medicine;
                changed = true;
                return {...medicine, 'medicineIndex': index};
              }(),
          ];
          if (prescription['verificationStatus'] != 'VERIFIED') {
            final status = prescription['status'];
            final safeStatus = status == 'PROCESSING'
                ? 'PROCESSING'
                : status == 'REVIEW_REQUIRED' || status == 'EXTRACTION_FAILED'
                ? status
                : 'PENDING_VERIFICATION';
            if (status != safeStatus) {
              prescription['status'] = safeStatus;
              changed = true;
            }
          }
        }
        final reminders = patient['reminders'] as List;
        final hasStructuredPrescription = prescriptions.any((item) => (item as Map)['medicines'] is List);
        if (!hasStructuredPrescription && reminders.isNotEmpty) {
          prescriptions.insert(0, <String, dynamic>{
            'id': 'local-migrated-${_newId()}',
            'processedAt': isoTimestamp(_now()),
            'status': 'PENDING_VERIFICATION',
            'verificationStatus': 'UNVERIFIED',
            'activePlan': false,
            'planRevision': 1,
            'medicines': [
              for (var index = 0; index < reminders.length; index++)
                <String, dynamic>{
                  'id': (reminders[index] as Map)['id'],
                  'medicineIndex': index,
                  'medicineName': (reminders[index] as Map)['medicineName'],
                  'dosageText': (reminders[index] as Map)['dosageText'],
                  'frequency': (reminders[index] as Map)['frequency'],
                  'administrationInstruction': null,
                  'extractedTimingText': null,
                  'confirmed': (reminders[index] as Map)['confirmed'] == true,
                  'requiresConfirmation': (reminders[index] as Map)['confirmed'] != true,
                  if ((reminders[index] as Map)['uncertaintyReason'] != null)
                    'uncertaintyReason': (reminders[index] as Map)['uncertaintyReason'],
                },
            ],
          });
          changed = true;
        }
        Map<String, dynamic>? findPrescription(bool Function(Map<String, dynamic>) test) {
          for (final item in prescriptions) {
            if (test(item as Map<String, dynamic>)) return item;
          }
          return null;
        }

        final active = findPrescription(
          (p) => p['id'] == patient['activePrescriptionId'] && p['verificationStatus'] == 'VERIFIED',
        );
        final nextActiveId = _truthy(active?['id']) ? active!['id'] : null;
        if (!patient.containsKey('activePrescriptionId') || patient['activePrescriptionId'] != nextActiveId) {
          patient['activePrescriptionId'] = nextActiveId;
          changed = true;
        }
        final normalizedReminders = <Map<String, dynamic>>[];
        for (final item in reminders) {
          final reminder = item as Map<String, dynamic>;
          final source = findPrescription((p) => p['id'] == reminder['prescriptionId']);
          Map<String, dynamic>? sourceMedicine;
          for (final medicine in (source?['medicines'] as List? ?? const [])) {
            final candidate = medicine as Map<String, dynamic>;
            if (candidate['id'] == reminder['medicineId'] || candidate['medicineName'] == reminder['medicineName']) {
              sourceMedicine = candidate;
              break;
            }
          }
          final medicineId = _truthy(reminder['medicineId'])
              ? reminder['medicineId']
              : _truthy(sourceMedicine?['id'])
              ? sourceMedicine!['id']
              : reminder['id'];
          final medicineIndex = _isInteger(reminder['medicineIndex'])
              ? reminder['medicineIndex']
              : sourceMedicine?['medicineIndex'] ?? 0;
          final planRevision = _truthy(reminder['planRevision'])
              ? reminder['planRevision']
              : _truthy(source?['planRevision'])
              ? source!['planRevision']
              : 1;
          if (medicineId != reminder['medicineId'] ||
              medicineIndex != reminder['medicineIndex'] ||
              planRevision != reminder['planRevision']) {
            changed = true;
          }
          final wasActive = _truthy(reminder['active']);
          final safeActive =
              wasActive &&
              prescriptions.any((p) {
                final prescription = p as Map<String, dynamic>;
                return prescription['id'] == reminder['prescriptionId'] &&
                    prescription['planRevision'] == planRevision &&
                    prescription['verificationStatus'] == 'VERIFIED' &&
                    prescription['activePlan'] == true;
              });
          if (wasActive && !safeActive) {
            revoked.addAll([for (final id in (reminder['notificationIds'] as List? ?? const [])) (id as num).toInt()]);
            changed = true;
          }
          normalizedReminders.add({
            ...reminder,
            'medicineId': medicineId,
            'medicineIndex': medicineIndex,
            'planRevision': planRevision,
            'active': safeActive,
          });
        }
        patient['reminders'] = normalizedReminders;
        patient['events'] = [
          for (final item in patient['events'] as List)
            () {
              final event = item as Map<String, dynamic>;
              if (event['status'] == 'SNOOZED' || _truthy(event['occurrenceId'])) return event;
              Map<String, dynamic>? reminder;
              for (final candidate in normalizedReminders) {
                if (candidate['id'] == event['reminderId']) {
                  reminder = candidate;
                  break;
                }
              }
              if (reminder == null) return event;
              final scheduledAt = event['scheduledAt'] as String;
              final scheduledDate = _truthy(event['scheduledDate'])
                  ? event['scheduledDate']
                  : dateOfScheduledAt(scheduledAt);
              final scheduledTime = _truthy(event['scheduledTime'])
                  ? event['scheduledTime']
                  : timeOfScheduledAt(scheduledAt);
              changed = true;
              return {
                ...event,
                'occurrenceId': [
                  patientId,
                  reminder['prescriptionId'],
                  reminder['planRevision'],
                  reminder['medicineId'],
                  scheduledDate,
                  scheduledTime,
                ].map((part) => part?.toString() ?? '').join('|'),
                'prescriptionId': reminder['prescriptionId'],
                'planRevision': reminder['planRevision'],
                'medicineIndex': reminder['medicineIndex'],
                'medicineId': reminder['medicineId'],
                'scheduledDate': scheduledDate,
                'scheduledTime': scheduledTime,
              };
            }(),
        ];
      }
      if (_notifications.supported && revoked.isNotEmpty) await _notifications.cancel(revoked.toSet().toList());
      if (changed) await _storage.write(jsonEncode(parsed));
      return ReminderStore.fromJson(parsed);
    } catch (_) {
      return ReminderStore();
    }
  }

  Future<void> _writeStore(ReminderStore store) => _storage.write(jsonEncode(store.toJson()));

  Future<(ReminderStore, PatientReminderStore)> _patientStore(String patientId) async {
    final store = await _readStore();
    final patient = store.patients[patientId] ?? PatientReminderStore();
    store.patients[patientId] = patient;
    return (store, patient);
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Prescriptions
  // ---------------------------------------------------------------------------------------------------------------

  /// An upload started: a PROCESSING record goes first (:552-558).
  Future<void> beginPrescriptionProcessing(String patientId) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    patient.prescriptions = [
      LocalPrescription(
        id: _newId(),
        processedAt: isoTimestamp(_now()),
        status: 'PROCESSING',
        verificationStatus: 'UNVERIFIED',
        activePlan: false,
        planRevision: 1,
        medicines: [],
      ),
      ...patient.prescriptions,
    ];
    await _writeStore(store);
  });

  /// Saves a prescription from the backend (:560-609). A verified prescription whose medicines are all confirmed
  /// becomes the active one and replaces, not merges with, the previous one: its reminders are switched off and
  /// their alarms cancelled. KNOWN ISSUE #8 (copied): one unconfirmed medicine keeps the whole prescription inactive.
  Future<MedicineReminderSnapshot> saveExtractedPrescription(PrescriptionReminderDraft draft) => _serial(() async {
    final (store, patient) = await _patientStore(draft.patientId);
    final previousActiveId = patient.activePrescriptionId;
    final prescription = LocalPrescription(
      id: draft.prescriptionId,
      processedAt: isoTimestamp(_now()),
      status: draft.extractionStatus == 'REVIEW_REQUIRED'
          ? 'REVIEW_REQUIRED'
          : draft.extractionStatus == 'EXTRACTION_FAILED' || draft.medicines.isEmpty
          ? 'EXTRACTION_FAILED'
          : draft.verificationStatus == 'VERIFIED'
          ? 'VERIFIED'
          : 'PENDING_VERIFICATION',
      verificationStatus: draft.verificationStatus,
      activePlan: draft.activePlan,
      planRevision: draft.planRevision,
      medicines: [
        for (final medicine in draft.medicines)
          LocalPrescriptionMedicine(
            id: medicine.id,
            medicineIndex: medicine.medicineIndex,
            medicineName: medicine.medicineName,
            dosageText: medicine.dosageText,
            frequency: medicine.frequency,
            administrationInstruction: medicine.timing ?? medicine.duration,
            extractedTimingText: medicine.timing,
            confirmed: medicine.confirmed,
            requiresConfirmation: medicine.requiresConfirmation,
            uncertaintyReason: medicine.uncertaintyReason,
          ),
      ],
    );
    patient.prescriptions = [
      prescription,
      ...patient.prescriptions.where((item) => item.id != prescription.id && item.status != 'PROCESSING'),
    ];
    if (prescription.verificationStatus == 'VERIFIED' &&
        prescription.medicines.isNotEmpty &&
        prescription.medicines.every((medicine) => medicine.confirmed)) {
      if (previousActiveId != null && previousActiveId.isNotEmpty && previousActiveId != prescription.id) {
        final ids = [
          for (final reminder in patient.reminders)
            if (reminder.prescriptionId == previousActiveId && reminder.active) ...reminder.notificationIds,
        ];
        if (_notifications.supported && ids.isNotEmpty) await _notifications.cancel(ids);
        for (final reminder in patient.reminders) {
          if (reminder.prescriptionId == previousActiveId) {
            reminder.active = false;
            reminder.notificationIds = [];
          }
        }
      }
      patient.activePrescriptionId = prescription.id;
    }
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  /// The upload failed: the PROCESSING record becomes EXTRACTION_FAILED (:611-616).
  Future<void> markPrescriptionExtractionFailed(String patientId) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    final latest = patient.prescriptions.isEmpty ? null : patient.prescriptions.first;
    if (latest?.status == 'PROCESSING') latest!.status = 'EXTRACTION_FAILED';
    await _writeStore(store);
  });

  // ---------------------------------------------------------------------------------------------------------------
  // What the screens show
  // ---------------------------------------------------------------------------------------------------------------

  Future<MedicineReminderSnapshot> snapshot(String patientId) => _serial(() async {
    final (_, patient) = await _patientStore(patientId);
    return _snapshotOf(patient);
  });

  /// Today's outcome per `<reminderId>:<HH:MM>` for [day], counting only [reminderIds] (:624-631, :670-679).
  Map<String, AdherenceAction> _outcomesForDay(PatientReminderStore patient, Set<String> reminderIds, String day) {
    final outcomes = <String, AdherenceAction>{};
    for (final event in patient.events) {
      if ((event.status == 'TAKEN' || event.status == 'SKIPPED' || event.status == 'NOT_TAKEN') &&
          reminderIds.contains(event.reminderId) &&
          (event.scheduledDate ?? dateOfScheduledAt(event.scheduledAt)) == day) {
        outcomes['${event.reminderId}:${event.scheduledTime ?? timeOfScheduledAt(event.scheduledAt)}'] = event.status;
      }
    }
    return outcomes;
  }

  /// Today's doses, doses taken, and the streak of past days on which every dose was taken (:618-657). An
  /// unfinished today does not end the streak; a dose recorded as not taken today does.
  MedicineReminderProgress _progress(PatientReminderStore patient) {
    final today = indiaDateKey(_now());
    final active = patient.reminders.where((reminder) => reminder.active).toList();
    final activeIds = {for (final reminder in active) reminder.id};
    List<LocalMedicineReminder> eligibleForDay(String day) => [
      for (final reminder in active)
        if (reminder.startDate.compareTo(day) <= 0 &&
            (reminder.endDate == null || reminder.endDate!.compareTo(day) >= 0))
          reminder,
    ];
    int count(List<LocalMedicineReminder> reminders) =>
        reminders.fold(0, (sum, reminder) => sum + reminder.times.length);
    int taken(List<LocalMedicineReminder> reminders, Map<String, AdherenceAction> outcomes) => reminders.fold(
      0,
      (sum, reminder) => sum + reminder.times.where((time) => outcomes['${reminder.id}:$time'] == 'TAKEN').length,
    );

    final todayReminders = eligibleForDay(today);
    final scheduledToday = count(todayReminders);
    final todayOutcomes = _outcomesForDay(patient, activeIds, today);
    final takenToday = taken(todayReminders, todayOutcomes);
    // NEW DESIGN (not in the PWA): the week strip. Read only, with the streak's own counting rules.
    final week = active.isEmpty
        ? const <DayAdherence>[]
        : [
            for (var offset = 6; offset >= 0; offset--)
              () {
                final day = previousDateKey(today, offset);
                final eligible = eligibleForDay(day);
                final outcomes = offset == 0 ? todayOutcomes : _outcomesForDay(patient, activeIds, day);
                return DayAdherence(date: day, scheduled: count(eligible), taken: taken(eligible, outcomes));
              }(),
          ];
    var streak = 0;
    final notTakenToday = todayReminders.any(
      (reminder) => reminder.times.any((time) {
        final outcome = todayOutcomes['${reminder.id}:$time'];
        return outcome == 'SKIPPED' || outcome == 'NOT_TAKEN';
      }),
    );
    if (notTakenToday) {
      return MedicineReminderProgress(scheduledToday: scheduledToday, takenToday: takenToday, week: week);
    }
    final firstOffset = scheduledToday > 0 && takenToday == scheduledToday ? 0 : 1;
    for (var offset = firstOffset; offset < 365; offset++) {
      final day = previousDateKey(today, offset);
      final eligible = eligibleForDay(day);
      if (eligible.isEmpty) break;
      final outcomes = offset == 0 ? todayOutcomes : _outcomesForDay(patient, activeIds, day);
      if (taken(eligible, outcomes) < count(eligible)) break;
      streak++;
    }
    return MedicineReminderProgress(
      scheduledToday: scheduledToday,
      takenToday: takenToday,
      currentStreakDays: streak,
      week: week,
    );
  }

  /// Only reminders of the active prescription and plan revision are shown (:659-691).
  MedicineReminderSnapshot _snapshotOf(PatientReminderStore patient) {
    LocalPrescription? activePrescription;
    for (final prescription in patient.prescriptions) {
      if (prescription.id == patient.activePrescriptionId) {
        activePrescription = prescription;
        break;
      }
    }
    final planReminders = activePrescription == null
        ? <LocalMedicineReminder>[]
        : [
            for (final reminder in patient.reminders)
              if (reminder.prescriptionId == activePrescription.id &&
                  reminder.planRevision == activePrescription.planRevision)
                reminder,
          ];
    final outcomes = _outcomesForDay(patient, {
      for (final reminder in planReminders) reminder.id,
    }, indiaDateKey(_now()));
    return MedicineReminderSnapshot(
      reminders: planReminders,
      progress: _progress(patient),
      notificationPermission: patient.notificationPermission,
      todayTakenKeys: [
        for (final entry in outcomes.entries)
          if (entry.value == 'TAKEN') entry.key,
      ],
      todayOutcomeByKey: outcomes,
      activePrescription: activePrescription,
    );
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Adherence questions answered on the phone
  // ---------------------------------------------------------------------------------------------------------------

  /// Answers "which medicine is pending today", "show yesterday's missed medicines", "my streak" and "I marked it
  /// taken by mistake" from the records on this phone, with no server call (`answerAdherenceQuestion`, :693-759).
  /// Returns null for every other question. Hindi when the app is in Hindi or the question has a Hindi word.
  /// "Today" and the dose times are India time (see KNOWN ISSUE #11).
  Future<String?> answerAdherenceQuestion(String patientId, String query, String language) async {
    final kind = classifyAdherenceQuestion(query);
    if (kind == null) return null;
    return _serial(() async {
      final (_, patient) = await _patientStore(patientId);
      final snapshot = _snapshotOf(patient);
      final hindi = language == 'hi' || _hindiQuestion.hasMatch(query);
      if (kind == 'CORRECTION') {
        if (_yesterdayWord.hasMatch(query)) {
          return hindi
              ? 'कल का रिकॉर्ड दवाइयाँ टैब से अभी नहीं बदल सकता। मैंने रिकॉर्ड नहीं बदला है।'
              : 'The Medicines tab cannot correct yesterday’s record yet. I have not changed it.';
        }
        return hindi
            ? 'आज की उसी दवा और समय के लिए दवाइयाँ टैब में “नहीं ली” चुनें। मैंने अभी रिकॉर्ड नहीं बदला है।'
            : 'For today’s dose, select “Not taken” in Medicines for the same medicine and time. I have not changed the record.';
      }
      if (kind == 'STREAK') {
        if (!snapshot.reminders.any((reminder) => reminder.active && reminder.confirmed)) {
          return hindi
              ? 'अभी कोई पुष्ट दवा रिमाइंडर नहीं है, इसलिए लेने की लगातार अवधि उपलब्ध नहीं है।'
              : 'No confirmed medicine reminders are active, so an adherence streak is unavailable.';
        }
        return hindi
            ? 'आपकी दर्ज दवा लेने की लगातार अवधि ${snapshot.progress.currentStreakDays} दिन है।'
            : 'Your recorded medicine adherence streak is ${snapshot.progress.currentStreakDays} days.';
      }
      final now = _now();
      final today = indiaDateKey(now);
      final day = kind == 'MISSED' ? previousDateKey(today) : today;
      final slots = [
        for (final reminder in snapshot.reminders)
          if (reminder.active &&
              reminder.confirmed &&
              reminder.startDate.compareTo(day) <= 0 &&
              (reminder.endDate == null || reminder.endDate!.isEmpty || reminder.endDate!.compareTo(day) >= 0))
            for (final time in reminder.times) (reminder: reminder, time: time),
      ];
      if (slots.isEmpty) {
        return hindi
            ? 'उस दिन के लिए कोई पुष्ट दवा रिमाइंडर दर्ज नहीं है।'
            : 'No confirmed medicine reminders are recorded for that day.';
      }
      // The last outcome recorded for each dose of that day, from every reminder (:718-724).
      final outcomes = <String, AdherenceAction>{};
      for (final event in patient.events) {
        if (event.status != 'TAKEN' && event.status != 'SKIPPED' && event.status != 'NOT_TAKEN') continue;
        final eventDay = (event.scheduledDate ?? '').isNotEmpty
            ? event.scheduledDate
            : dateOfScheduledAt(event.scheduledAt);
        if (eventDay != day) continue;
        final eventTime = (event.scheduledTime ?? '').isNotEmpty
            ? event.scheduledTime
            : timeOfScheduledAt(event.scheduledAt);
        outcomes['${event.reminderId}:$eventTime'] = event.status;
      }
      final scheduled = <String>[];
      final unrecorded = <String>[];
      final notTaken = <String>[];
      final skipped = <String>[];
      for (final (:reminder, :time) in slots) {
        final status = outcomes['${reminder.id}:$time'];
        if (status == 'TAKEN') continue;
        final label = '${reminder.medicineName} — $time';
        if (status == 'SKIPPED') {
          skipped.add(label);
        } else if (status == 'NOT_TAKEN') {
          notTaken.add(label);
        } else if (kind == 'PENDING' && (DateTime.tryParse('${day}T$time:00+05:30')?.isAfter(now) ?? false)) {
          scheduled.add(label);
        } else {
          unrecorded.add(label);
        }
      }
      if (scheduled.isEmpty && unrecorded.isEmpty && notTaken.isEmpty && skipped.isEmpty) {
        return hindi
            ? 'उस दिन के सभी पुष्ट रिमाइंडर “ले ली” दर्ज हैं।'
            : 'All confirmed reminders for that day are recorded as taken.';
      }
      final parts = hindi
          ? [
              if (scheduled.isNotEmpty) 'आगे के रिमाइंडर: ${scheduled.join(', ')}',
              if (unrecorded.isNotEmpty) 'समय बीत गया, लेने का रिकॉर्ड नहीं: ${unrecorded.join(', ')}',
              if (notTaken.isNotEmpty) '“नहीं ली” दर्ज: ${notTaken.join(', ')}',
              if (skipped.isNotEmpty) '“छोड़ दी” दर्ज: ${skipped.join(', ')}',
            ]
          : [
              if (scheduled.isNotEmpty) 'Upcoming reminders: ${scheduled.join(', ')}',
              if (unrecorded.isNotEmpty) 'Time passed, no taken record: ${unrecorded.join(', ')}',
              if (notTaken.isNotEmpty) 'Marked not taken: ${notTaken.join(', ')}',
              if (skipped.isNotEmpty) 'Marked skipped: ${skipped.join(', ')}',
            ];
      final opening = hindi
          ? (kind == 'MISSED' ? 'कल का रिकॉर्ड: ' : 'आज का रिकॉर्ड: ')
          : (kind == 'MISSED' ? 'Yesterday’s record: ' : 'Today’s record: ');
      final closing = hindi
          ? '। रिकॉर्ड न होना पक्की छूटी खुराक नहीं है; दवाइयाँ टैब में जाँचें।'
          : '. No record alone does not confirm a missed dose; check Medicines.';
      return '$opening${parts.join(hindi ? '। ' : '. ')}$closing';
    });
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Alarms
  // ---------------------------------------------------------------------------------------------------------------

  /// Reminders that may ring: active, confirmed, and of a verified active plan with the same revision (:806-812).
  bool _schedulable(PatientReminderStore patient, LocalMedicineReminder reminder) =>
      reminder.active &&
      reminder.confirmed &&
      patient.prescriptions.any(
        (prescription) =>
            prescription.id == reminder.prescriptionId &&
            prescription.verificationStatus == 'VERIFIED' &&
            prescription.activePlan &&
            prescription.planRevision == reminder.planRevision,
      );

  /// Asks for notification permission if it is not given yet (:788-797).
  Future<NotificationPermissionState> _permission(PatientReminderStore patient) async {
    if (!_notifications.supported) {
      patient.notificationPermission = 'unavailable';
      return 'unavailable';
    }
    final granted = await _notifications.isPermissionGranted() || await _notifications.requestPermission();
    patient.notificationPermission = granted ? 'granted' : 'denied';
    return patient.notificationPermission;
  }

  /// Cancels all of this patient's alarms, then schedules one daily alarm per dose time (:799-827).
  /// KNOWN ISSUE #11 (copied): the alarm rings at the phone's clock time, not India time.
  Future<void> _syncNotifications(String patientId, PatientReminderStore patient) async {
    if (!_notifications.supported || patient.notificationPermission != 'granted') return;
    final ids = [for (final reminder in patient.reminders) ...reminder.notificationIds];
    if (ids.isNotEmpty) await _notifications.cancel(ids);
    for (final reminder in patient.reminders) {
      reminder.notificationIds = [
        for (final time in reminder.times) reminderNotificationId('$patientId:${reminder.id}:$time'),
      ];
    }
    final alarms = <ReminderAlarm>[
      for (final reminder in patient.reminders)
        if (_schedulable(patient, reminder))
          for (var index = 0; index < reminder.times.length; index++)
            ReminderAlarm(
              id: reminder.notificationIds[index],
              title: _reminderTitle,
              body: '${reminder.medicineName} लेने का समय हो गया है।',
              patientId: patientId,
              reminderId: reminder.id,
              scheduledTime: reminder.times[index],
              dailyHour: int.tryParse(reminder.times[index].split(':').first),
              dailyMinute: int.tryParse(reminder.times[index].split(':').last),
            ),
    ];
    if (alarms.isNotEmpty) await _notifications.schedule(alarms);
  }

  /// Logout or account switch: cancels this patient's waiting alarms so they never ring for the next person
  /// (:829-837).
  Future<void> suspendNotifications(String patientId) => _serial(() async {
    if (!_notifications.supported) return;
    final ids = [
      for (final alarm in await _notifications.pending())
        if (alarm.patientId == patientId) alarm.id,
    ];
    if (ids.isNotEmpty) await _notifications.cancel(ids);
  });

  /// After login, a restart or a settings change: when any expected alarm is missing, schedules them all again
  /// (:839-858).
  Future<MedicineReminderSnapshot> reconcileNotifications(String patientId) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    if (!_notifications.supported) return _snapshotOf(patient);
    final granted = await _notifications.isPermissionGranted();
    patient.notificationPermission = granted ? 'granted' : 'denied';
    if (granted) {
      final pendingIds = {for (final alarm in await _notifications.pending()) alarm.id};
      final expectedIds = [
        for (final reminder in patient.reminders)
          if (_schedulable(patient, reminder))
            for (final time in reminder.times) reminderNotificationId('$patientId:${reminder.id}:$time'),
      ];
      if (expectedIds.any((id) => !pendingIds.contains(id))) await _syncNotifications(patientId, patient);
    }
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  Future<MedicineReminderSnapshot> enableNotifications(String patientId) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    if (await _permission(patient) == 'granted') await _syncNotifications(patientId, patient);
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  // ---------------------------------------------------------------------------------------------------------------
  // Reminders
  // ---------------------------------------------------------------------------------------------------------------

  /// Creates the reminders of a reviewed draft (:860-923). Needs the saved prescription to be verified, active and
  /// of the same revision. Replaces (not merges) earlier reminders of the same prescription and revision.
  Future<MedicineReminderSnapshot> confirmDraft(PrescriptionReminderDraft draft) => _serial(() async {
    final (store, patient) = await _patientStore(draft.patientId);
    final verified = patient.prescriptions.any(
      (prescription) =>
          prescription.id == draft.prescriptionId &&
          prescription.verificationStatus == 'VERIFIED' &&
          prescription.activePlan &&
          prescription.planRevision == draft.planRevision,
    );
    if (draft.verificationStatus != 'VERIFIED' || !verified) {
      throw const ReminderException('VERIFIED_PRESCRIPTION_REQUIRED');
    }
    final now = _now();
    final reminders = [
      for (final medicine in draft.medicines)
        LocalMedicineReminder(
          id: '${draft.prescriptionId}:${draft.planRevision}:${medicine.id}',
          prescriptionId: draft.prescriptionId,
          planRevision: draft.planRevision,
          medicineId: medicine.id,
          medicineIndex: medicine.medicineIndex,
          medicineName: medicine.medicineName,
          dosageText: medicine.dosageText,
          frequency: medicine.frequency,
          times: medicine.times.where((time) => time.isNotEmpty).toList(),
          startDate: indiaDateKey(now),
          // As in the PWA, a medicine with no time slots at all counts as "every time is set".
          active: medicine.enabled && medicine.confirmed && medicine.times.every((time) => time.isNotEmpty),
          confirmed: medicine.confirmed,
          uncertaintyReason: medicine.uncertaintyReason,
          notificationIds: [],
          createdAt: isoTimestamp(now),
        ),
    ];
    for (final prescription in patient.prescriptions) {
      if (prescription.id != draft.prescriptionId) continue;
      prescription.status = 'VERIFIED';
      for (final medicine in prescription.medicines) {
        for (final draftMedicine in draft.medicines) {
          if (draftMedicine.id != medicine.id) continue;
          medicine.confirmed = draftMedicine.confirmed;
          medicine.requiresConfirmation = draftMedicine.requiresConfirmation;
          medicine.uncertaintyReason = draftMedicine.uncertaintyReason;
          break;
        }
      }
    }
    for (final prescription in patient.prescriptions) {
      if (prescription.id != draft.prescriptionId) continue;
      if (prescription.verificationStatus == 'VERIFIED' &&
          prescription.medicines.isNotEmpty &&
          prescription.medicines.every((medicine) => medicine.confirmed)) {
        patient.activePrescriptionId = prescription.id;
      }
      break;
    }
    bool samePlan(LocalMedicineReminder reminder) =>
        reminder.prescriptionId == draft.prescriptionId && reminder.planRevision == draft.planRevision;
    if (_notifications.supported) {
      final obsoleteIds = [
        for (final reminder in patient.reminders)
          if (samePlan(reminder)) ...reminder.notificationIds,
      ];
      if (obsoleteIds.isNotEmpty) await _notifications.cancel(obsoleteIds);
    }
    patient.reminders = [...patient.reminders.where((reminder) => !samePlan(reminder)), ...reminders];
    await _writeStore(store);
    if (await _permission(patient) == 'granted') await _syncNotifications(draft.patientId, patient);
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  /// Changes a reminder's times or switches it on or off (:933-946). Empty times are removed.
  /// KNOWN ISSUE #6 (copied): "clear all" only switches reminders off, through this call.
  Future<MedicineReminderSnapshot> updateReminder(
    String patientId,
    String reminderId, {
    required List<String> times,
    required bool active,
  }) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    LocalMedicineReminder? target;
    for (final reminder in patient.reminders) {
      if (reminder.id == reminderId) {
        target = reminder;
        break;
      }
    }
    final verified =
        target != null &&
        patient.prescriptions.any(
          (prescription) => prescription.id == target!.prescriptionId && prescription.verificationStatus == 'VERIFIED',
        );
    if (active && !verified) throw const ReminderException('VERIFIED_PRESCRIPTION_REQUIRED');
    for (final reminder in patient.reminders) {
      if (reminder.id != reminderId) continue;
      reminder.times = times.where((time) => time.isNotEmpty).toList();
      reminder.active = active;
    }
    await _syncNotifications(patientId, patient);
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  Future<MedicineReminderSnapshot> deleteReminder(String patientId, String reminderId) => _serial(() async {
    final (store, patient) = await _patientStore(patientId);
    for (final reminder in patient.reminders) {
      if (reminder.id != reminderId) continue;
      if (_notifications.supported && reminder.notificationIds.isNotEmpty) {
        await _notifications.cancel(reminder.notificationIds);
      }
      break;
    }
    patient.reminders = patient.reminders.where((reminder) => reminder.id != reminderId).toList();
    await _writeStore(store);
    return _snapshotOf(patient);
  });

  // ---------------------------------------------------------------------------------------------------------------
  // Taken / Not taken / Later
  // ---------------------------------------------------------------------------------------------------------------

  /// Records today's outcome for one dose time (:959-998). Only for an active reminder of the active verified
  /// plan, and only for a time the reminder has. One outcome per dose: a new tap replaces the old one.
  /// Nothing is sent to the backend.
  Future<void> _recordOutcome(String patientId, String reminderId, String time, AdherenceAction status) async {
    final (store, patient) = await _patientStore(patientId);
    LocalMedicineReminder? reminder;
    for (final item in patient.reminders) {
      if (item.id == reminderId) {
        reminder = item;
        break;
      }
    }
    LocalPrescription? activePrescription;
    for (final item in patient.prescriptions) {
      if (item.id == patient.activePrescriptionId) {
        activePrescription = item;
        break;
      }
    }
    if (reminder == null ||
        !reminder.active ||
        activePrescription == null ||
        activePrescription.verificationStatus != 'VERIFIED' ||
        !activePrescription.activePlan ||
        reminder.prescriptionId != activePrescription.id ||
        reminder.planRevision != activePrescription.planRevision ||
        !reminder.times.contains(time)) {
      throw const ReminderException('ACTIVE_VERIFIED_REMINDER_REQUIRED');
    }
    final now = _now();
    final scheduledDate = indiaDateKey(now);
    final scheduledAt = '${scheduledDate}T$time:00+05:30';
    final occurrenceId = occurrenceIdentity(patientId, reminder, scheduledDate, time);
    final existingIndex = patient.events.indexWhere(
      (event) =>
          event.status != 'SNOOZED' &&
          (event.occurrenceId == occurrenceId || (event.reminderId == reminderId && event.scheduledAt == scheduledAt)),
    );
    if (existingIndex >= 0 && patient.events[existingIndex].status == status) return;
    final next = LocalReminderEvent(
      id: existingIndex >= 0 ? patient.events[existingIndex].id : _newId(),
      occurrenceId: occurrenceId,
      reminderId: reminderId,
      medicineId: reminder.medicineId,
      prescriptionId: reminder.prescriptionId,
      planRevision: reminder.planRevision,
      medicineIndex: reminder.medicineIndex,
      scheduledDate: scheduledDate,
      scheduledTime: time,
      scheduledAt: scheduledAt,
      acknowledgedAt: isoTimestamp(now),
      status: status,
    );
    if (existingIndex >= 0) {
      patient.events[existingIndex] = next;
    } else {
      patient.events.add(next);
    }
    await _writeStore(store);
  }

  Future<MedicineReminderSnapshot> recordAdherenceFromApp(
    String patientId,
    String reminderId,
    String time,
    AdherenceAction status,
  ) => _serial(() async {
    await _recordOutcome(patientId, reminderId, time, status);
    final (_, patient) = await _patientStore(patientId);
    return _snapshotOf(patient);
  });

  /// The "ले ली" (taken) button on an alarm. Errors are ignored, as in the PWA (:778-781).
  Future<void> recordTakenFromAlarm(String patientId, String reminderId, String time) => _serial(() async {
    await _recordOutcome(patientId, reminderId, time, 'TAKEN');
  });

  /// Reminds once more in 15 minutes (:1005-1023). A snooze is not an outcome: the dose stays unrecorded.
  /// KNOWN ISSUE #7 (copied): at most one snooze per medicine per day, not per dose time.
  Future<void> _snooze(String patientId, String reminderId, String time) async {
    final (store, patient) = await _patientStore(patientId);
    final now = _now();
    final today = indiaDateKey(now);
    final scheduledAt = '${today}T$time:00+05:30';
    final priorSnoozes = patient.events
        .where(
          (event) =>
              event.status == 'SNOOZED' &&
              event.reminderId == reminderId &&
              dateOfScheduledAt(event.scheduledAt) == today,
        )
        .length;
    if (priorSnoozes >= maxSnoozesPerSlot) return;
    // As in the PWA, the snooze record stores the reminder id as its medicine id.
    patient.events.add(
      LocalReminderEvent(
        id: _newId(),
        reminderId: reminderId,
        medicineId: reminderId,
        scheduledAt: scheduledAt,
        acknowledgedAt: isoTimestamp(now),
        status: 'SNOOZED',
      ),
    );
    LocalMedicineReminder? reminder;
    for (final item in patient.reminders) {
      if (item.id == reminderId) {
        reminder = item;
        break;
      }
    }
    if (_notifications.supported && patient.notificationPermission == 'granted' && reminder != null) {
      await _notifications.schedule([
        ReminderAlarm(
          id: reminderNotificationId('$patientId:$reminderId:$today:snooze:$priorSnoozes'),
          title: _reminderTitle,
          body: '${reminder.medicineName} लेने की याद दिला रहे हैं।',
          patientId: patientId,
          reminderId: reminderId,
          scheduledTime: time,
          at: now.add(snoozeDuration),
        ),
      ]);
    }
    await _writeStore(store);
  }

  Future<MedicineReminderSnapshot> snoozeFromApp(String patientId, String reminderId, String time) => _serial(() async {
    await _snooze(patientId, reminderId, time);
    final (_, patient) = await _patientStore(patientId);
    return _snapshotOf(patient);
  });

  /// The "बाद में याद दिलाएँ" (remind me later) button on an alarm (:782).
  Future<void> snoozeFromAlarm(String patientId, String reminderId, String time) =>
      _serial(() => _snooze(patientId, reminderId, time));

  /// Listens for taps on reminder alarms (`initialize`, :761-786). "ले ली" saves Taken (a failure is ignored and
  /// nothing else happens); "बाद में याद दिलाएँ" snoozes. Then, and after a tap on the alarm itself, [onAction] gets
  /// the alarm's patient so the screen can refresh. Where the phone cannot show alarms, nothing listens.
  Future<void Function()> initialize(void Function(String patientId) onAction) async {
    if (!_notifications.supported) return () {};
    return _notifications.listen((response) async {
      final patientId = response.patientId;
      final reminderId = response.reminderId;
      final time = response.scheduledTime;
      if (patientId.isEmpty || reminderId.isEmpty || time.isEmpty) return;
      try {
        if (response.actionId == reminderActionTaken) await recordTakenFromAlarm(patientId, reminderId, time);
        if (response.actionId == reminderActionSnooze) await snoozeFromAlarm(patientId, reminderId, time);
      } catch (_) {
        return;
      }
      onAction(patientId);
    });
  }
}

/// JavaScript truthiness for stored JSON values.
bool _truthy(Object? value) =>
    value != null && value != false && value != '' && !(value is num && (value == 0 || value.isNaN));

/// JavaScript `Number.isInteger`.
bool _isInteger(Object? value) =>
    value is int || (value is double && value.isFinite && value == value.truncateToDouble());
