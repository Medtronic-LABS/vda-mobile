import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_state_cards.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';

/// Opens the phone's time picker and returns "HH:MM", or null when the patient cancels.
typedef ReminderTimePicker = Future<String?> Function(BuildContext context, String current);

Future<String?> _showClockPicker(BuildContext context, String current) async {
  final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(current);
  final picked = await showTimePicker(
    context: context,
    initialTime: match == null
        ? const TimeOfDay(hour: 8, minute: 0)
        : TimeOfDay(hour: int.parse(match.group(1)!), minute: int.parse(match.group(2)!)),
  );
  if (picked == null) return null;
  return '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
}

/// The full-screen reminder window (PWA vda-mobile/src/components/MedicineRemindersModal.tsx).
///
/// With a draft it reviews a prescription and saves the chosen times ("draft mode"); without one it manages the
/// saved reminders ("manage mode"). Texts, checks and saving are copied from the PWA. The look is the NEW DESIGN
/// (see parity/design_deviations.md).
///
/// The phone's time picker has no "clear" button, so the PWA's KNOWN ISSUE #9 (clearing a time deletes that dose)
/// cannot happen here.
class MedicineRemindersScreen extends ConsumerStatefulWidget {
  const MedicineRemindersScreen({super.key, required this.onClose, ReminderTimePicker? pickTime})
    : pickTime = pickTime ?? _showClockPicker;

  final VoidCallback onClose;
  final ReminderTimePicker pickTime;

  @override
  ConsumerState<MedicineRemindersScreen> createState() => _MedicineRemindersScreenState();
}

class _MedicineRemindersScreenState extends ConsumerState<MedicineRemindersScreen> {
  PrescriptionReminderDraft? _draft;
  bool _busy = false;
  String _notice = '';

  MedicineRemindersController get _controller => ref.read(medicineRemindersControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _draft = ref.read(medicineRemindersControllerProvider).draft;
    // A new draft from the app replaces the one on screen and clears the notice (MedicineRemindersModal.tsx:33).
    // KNOWN ISSUE #54 (copied): every prescription status check (each 60 s, App.tsx:741-743) makes a new draft, so a
    // patient who takes longer than that loses their choices.
    ref.listenManual(medicineRemindersControllerProvider.select((state) => state.draft), (_, draft) {
      setState(() {
        _draft = draft;
        _notice = '';
      });
    });
  }

  bool get _hi => ref.read(languageProvider) == 'hi';

  /// The PWA's `text(lang, hi, en)`: Hindi only for 'hi'.
  String _t(String hi, String en) => _hi ? hi : en;

  void _changeDraftMedicine(String id, DraftMedicineReminder Function(DraftMedicineReminder medicine) change) {
    final draft = _draft;
    if (draft == null) return;
    setState(() {
      _draft = draft.copyWith(
        medicines: [for (final medicine in draft.medicines) medicine.id == id ? change(medicine) : medicine],
      );
    });
  }

  Future<void> _pickDraftTime(DraftMedicineReminder medicine, int index) async {
    final picked = await widget.pickTime(context, medicine.times[index]);
    if (picked == null || !mounted) return;
    _changeDraftMedicine(medicine.id, (current) {
      final times = [...current.times];
      times[index] = picked;
      return current.copyWith(times: times);
    });
  }

  /// MedicineRemindersModal.tsx:47-61.
  Future<void> _confirmDraft() async {
    final draft = _draft;
    if (draft == null || _busy) return;
    if (draft.verificationStatus != 'VERIFIED') {
      setState(
        () => _notice = _t(
          'स्वास्थ्यकर्मी द्वारा सत्यापन होने तक रिमाइंडर चालू नहीं किए जा सकते।',
          'Reminders cannot be enabled until a health worker verifies the prescription.',
        ),
      );
      return;
    }
    final enabled = draft.medicines.where((medicine) => medicine.enabled).toList();
    if (enabled.isEmpty) {
      setState(() => _notice = _t('कम से कम एक दवा चुनें।', 'Select at least one medicine.'));
      return;
    }
    final invalid = enabled.any((medicine) => !medicine.confirmed || medicine.times.any((time) => time.isEmpty));
    if (invalid) {
      setState(
        () => _notice = _t(
          'हर चुनी हुई दवा का समय भरें और अनिश्चित जानकारी की पुष्टि करें।',
          'Set a time and confirm any uncertain information for each selected medicine.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _notice = '';
    });
    try {
      await _controller.confirmDraft(draft);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = _t(
            'रिमाइंडर अभी सेव नहीं हो पाए। कृपया फिर कोशिश करें।',
            'Reminders could not be saved. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// MedicineRemindersModal.tsx:62-67. Every change in manage mode is saved at once.
  Future<void> _updateReminder(
    LocalMedicineReminder reminder, {
    required List<String> times,
    required bool active,
  }) async {
    setState(() {
      _busy = true;
      _notice = '';
    });
    try {
      await _controller.updateReminder(reminder.id, times: times, active: active);
    } catch (_) {
      if (mounted) setState(() => _notice = _t('रिमाइंडर अपडेट नहीं हो पाया।', 'Reminder could not be updated.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickReminderTime(LocalMedicineReminder reminder, int index) async {
    final picked = await widget.pickTime(context, reminder.times[index]);
    if (picked == null || !mounted) return;
    final times = [...reminder.times];
    times[index] = picked;
    await _updateReminder(reminder, times: times, active: reminder.active);
  }

  /// MedicineRemindersModal.tsx:72-77.
  Future<void> _deleteReminder(String id) async {
    setState(() {
      _busy = true;
      _notice = '';
    });
    try {
      await _controller.deleteReminder(id);
    } catch (_) {
      if (mounted) setState(() => _notice = _t('रिमाइंडर हटाया नहीं जा सका।', 'Reminder could not be removed.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    final texts = medicinesTextsFor(lang);
    final state = ref.watch(medicineRemindersControllerProvider);
    final draft = _draft;
    final syncError = state.contextSyncError;

    final children = <Widget>[
      if (syncError != null) SyncErrorNote(text: syncError),
      if (draft != null) ..._draftMode(texts, draft) else ..._manageMode(texts, state.snapshot),
    ];

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: ColoredBox(
        key: const Key('medicine-reminders-screen'),
        color: VdaColors.slate950,
        child: Column(
          children: [
            _ScreenHeader(
              title: _t('दवा रिमाइंडर', 'Medicine reminders'),
              subtitle: _t(
                'रिमाइंडर का चुना समय इस फोन में सेव रहता है।',
                'Your chosen reminder time is stored on this phone.',
              ),
              closeLabel: _t('बंद करें', 'Close'),
              onClose: widget.onClose,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _noticeLine() => Semantics(
    liveRegion: true,
    child: MedCard(
      key: const Key('reminders-notice'),
      color: VdaColors.amber950.withValues(alpha: 0.35),
      borderColor: VdaColors.amber400.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.circleAlert, size: 22, color: VdaColors.amber300),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_notice, style: MedStyles.secondary.copyWith(color: VdaColors.amber100)),
          ),
        ],
      ),
    ),
  );

  /// MedicineRemindersModal.tsx:88-111.
  List<Widget> _draftMode(MedicinesTexts texts, PrescriptionReminderDraft draft) {
    final canActivate = draft.verificationStatus == 'VERIFIED';
    final reason = draft.patientReviewReason;
    final hasReason = reason != null && reason.isNotEmpty;
    final String status;
    if (canActivate) {
      status = _t(
        'दवा की जानकारी सत्यापित हो गई है। अब रिमाइंडर का समय आप अपनी सुविधा के अनुसार चुनेंगे; यह डॉक्टर द्वारा लिखा समय नहीं है।',
        'The medicine information is verified. You may now choose convenient reminder times; these are not prescribed times.',
      );
    } else if (draft.verificationStatus == 'NEEDS_RESUBMISSION') {
      status = hasReason
          ? reason
          : _t(
              'स्वास्थ्यकर्मी को पर्ची की साफ़ फोटो या PDF चाहिए।',
              'The health worker needs a clearer photo or PDF of the prescription.',
            );
    } else if (draft.verificationStatus == 'REJECTED') {
      status = hasReason
          ? reason
          : _t(
              'स्वास्थ्यकर्मी इस पर्ची को सत्यापित नहीं कर पाए।',
              'The health worker could not verify this prescription.',
            );
    } else if (draft.extractionStatus == 'REVIEW_REQUIRED') {
      // KNOWN ISSUE #53 (copied): every unchecked draft is marked REVIEW_REQUIRED (prescriptionToReminderDraft), so
      // a prescription that is only waiting for its check is called unclear, and the text below never shows.
      status = _t(
        'पर्ची साफ़ नहीं पढ़ी गई। कृपया साफ़ फोटो दोबारा भेजें।',
        'The prescription was not read clearly. Please upload a clearer photo.',
      );
    } else {
      status = _t(
        'पर्ची की जानकारी की जाँच बाकी है। सत्यापन के बाद ही रिमाइंडर का समय चुना जा सकेगा।',
        'Prescription verification is pending. Reminder times can be chosen only after verification.',
      );
    }

    return [
      MedCard(
        key: const Key('reminders-draft-intro'),
        color: VdaColors.emerald950.withValues(alpha: 0.5),
        borderColor: VdaColors.emerald500.withValues(alpha: 0.35),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              canActivate ? LucideIcons.shieldCheck : LucideIcons.hourglass,
              size: 24,
              color: canActivate ? VdaColors.emerald400 : VdaColors.amber300,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(
                      'इस पर्ची में डॉक्टर ने ये दवाइयाँ लिखी हैं:',
                      'These medicines are written on the prescription:',
                    ),
                    style: MedStyles.cardTitle.copyWith(color: VdaColors.emerald100),
                  ),
                  const SizedBox(height: 6),
                  Text(status, style: MedStyles.secondary),
                ],
              ),
            ),
          ],
        ),
      ),
      if (draft.medicines.isEmpty && canActivate)
        MedCard(
          color: VdaColors.amber950.withValues(alpha: 0.3),
          borderColor: VdaColors.amber400.withValues(alpha: 0.4),
          child: Text(
            _t('सत्यापित दवा की जानकारी उपलब्ध नहीं है।', 'Verified medicine information is unavailable.'),
            style: MedStyles.body.copyWith(color: VdaColors.amber100),
          ),
        ),
      for (final medicine in draft.medicines)
        MedCard(
          key: Key('draft-medicine-${medicine.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MedicineHeading(name: medicine.medicineName, dose: medicine.dosageText, frequency: medicine.frequency),
              if (canActivate) ...[
                const SizedBox(height: 12),
                _ToggleButton(
                  key: Key('draft-enable-${medicine.id}'),
                  on: medicine.enabled,
                  onIcon: LucideIcons.bellRing,
                  offIcon: LucideIcons.bellOff,
                  label: _t('रिमाइंडर', 'Reminder'),
                  onChanged: (value) =>
                      _changeDraftMedicine(medicine.id, (current) => current.copyWith(enabled: value)),
                ),
              ],
              if (canActivate && medicine.enabled) ...[
                const SizedBox(height: 12),
                for (var index = 0; index < medicine.times.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TimeRow(
                      key: Key('draft-time-${medicine.id}-$index'),
                      label: medicine.times.length > 1 ? '${_t('समय', 'Time')} ${index + 1}' : _t('समय', 'Time'),
                      time: medicine.times[index],
                      texts: texts,
                      emptyText: _t('समय चुनें', 'Choose time'),
                      onTap: () => _pickDraftTime(medicine, index),
                    ),
                  ),
                if (medicine.requiresConfirmation)
                  _ConfirmCheck(
                    key: Key('draft-confirm-${medicine.id}'),
                    checked: medicine.confirmed,
                    // `uncertaintyReason || ...`: an empty reason also gets the general text.
                    text: (medicine.uncertaintyReason ?? '').isNotEmpty
                        ? medicine.uncertaintyReason!
                        : _t('कृपया जानकारी की पुष्टि करें।', 'Please confirm this information.'),
                    onChanged: (value) =>
                        _changeDraftMedicine(medicine.id, (current) => current.copyWith(confirmed: value)),
                  ),
              ],
            ],
          ),
        ),
      if (_notice.isNotEmpty) _noticeLine(),
      if (canActivate)
        MedButton(
          key: const Key('reminders-save'),
          icon: LucideIcons.circleCheckBig,
          label: _busy ? _t('सेव हो रहा है…', 'Saving…') : _t('रिमाइंडर का समय सेव करें', 'Save reminder preferences'),
          onTap: _busy || draft.medicines.isEmpty ? null : _confirmDraft,
        ),
    ];
  }

  /// MedicineRemindersModal.tsx:112-123.
  List<Widget> _manageMode(MedicinesTexts texts, MedicineReminderSnapshot snapshot) {
    final progress = snapshot.progress;
    final permission = snapshot.notificationPermission;
    return [
      MedCard(
        key: const Key('reminders-today'),
        color: VdaColors.emerald950.withValues(alpha: 0.5),
        borderColor: VdaColors.emerald500.withValues(alpha: 0.35),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t('आज की दवाइयाँ', 'Today’s medicines'),
                    style: MedStyles.cardTitle.copyWith(color: VdaColors.emerald100),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _t(
                      'आज ${progress.takenToday}/${progress.scheduledToday} रिमाइंडर पूरे',
                      '${progress.takenToday}/${progress.scheduledToday} reminders completed today',
                    ),
                    style: MedStyles.body,
                  ),
                  if (progress.currentStreakDays > 1) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(LucideIcons.flame, size: 20, color: VdaColors.amber400),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _t(
                              '${progress.currentStreakDays} दिन से रिमाइंडर पूरे किए',
                              'Reminders completed for ${progress.currentStreakDays} days',
                            ),
                            style: MedStyles.secondary.copyWith(color: VdaColors.emerald200),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Icon(LucideIcons.circleCheckBig, size: 30, color: VdaColors.emerald300),
          ],
        ),
      ),
      if (permission != 'granted')
        MedCard(
          key: const Key('reminders-notifications'),
          color: VdaColors.amber950.withValues(alpha: 0.35),
          borderColor: VdaColors.amber400.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.bellOff, size: 22, color: VdaColors.amber400),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      permission == 'unavailable'
                          ? _t(
                              'इस ब्राउज़र में डिवाइस नोटिफिकेशन शेड्यूल नहीं किए जा सकते। आपके चुने समय स्थानीय रूप से सेव हैं; समय पर फोन अलर्ट के लिए Android ऐप का उपयोग करें।',
                              'This browser cannot schedule device notifications. Your selected times are saved locally; use the Android app for timed phone alerts.',
                            )
                          : permission == 'denied'
                          ? _t(
                              'नोटिफिकेशन बंद हैं। समय पर याद दिलाने के लिए इन्हें अनुमति दें।',
                              'Notifications are off. Allow them for timely reminders.',
                            )
                          : _t(
                              'रिमाइंडर इस फोन में सेव हैं। नोटिफिकेशन चालू करने पर समय पर याद दिलाया जाएगा।',
                              'Reminders are saved on this phone. Enable notifications for timely alerts.',
                            ),
                      style: MedStyles.secondary.copyWith(color: VdaColors.amber100),
                    ),
                  ),
                ],
              ),
              if (permission != 'unavailable') ...[
                const SizedBox(height: 12),
                MedButton(
                  key: const Key('reminders-enable-notifications'),
                  icon: LucideIcons.bellRing,
                  label: _t('नोटिफिकेशन चालू करें', 'Enable notifications'),
                  kind: MedButtonKind.warning,
                  // Not handled in the PWA either (MedicineRemindersModal.tsx:118).
                  onTap: _busy
                      ? null
                      : () => unawaited(_controller.enableNotifications().then<void>((_) {}, onError: (Object _) {})),
                ),
              ],
            ],
          ),
        ),
      if (snapshot.reminders.isEmpty)
        MedCard(
          key: const Key('reminders-empty'),
          child: Text(
            _t(
              'अभी कोई दवा रिमाइंडर नहीं है। पर्ची अपलोड करके रिमाइंडर जोड़ें।',
              'No medicine reminders yet. Upload a prescription to add reminders.',
            ),
            style: MedStyles.body.copyWith(color: VdaColors.slate300),
          ),
        ),
      for (final reminder in snapshot.reminders)
        MedCard(
          key: Key('manage-reminder-${reminder.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MedicineHeading(name: reminder.medicineName, dose: reminder.dosageText, frequency: reminder.frequency),
              const SizedBox(height: 12),
              _ToggleButton(
                key: Key('manage-active-${reminder.id}'),
                on: reminder.active,
                onIcon: LucideIcons.bellRing,
                offIcon: LucideIcons.bellOff,
                label: reminder.active ? _t('चालू', 'On') : _t('बंद', 'Off'),
                onChanged: (value) => _updateReminder(reminder, times: reminder.times, active: value),
              ),
              const SizedBox(height: 12),
              for (var index = 0; index < reminder.times.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TimeRow(
                    key: Key('manage-time-${reminder.id}-$index'),
                    label: reminder.times.length > 1 ? '${_t('समय', 'Time')} ${index + 1}' : _t('समय', 'Time'),
                    time: reminder.times[index],
                    texts: texts,
                    emptyText: _t('समय चुनें', 'Choose time'),
                    onTap: () => _pickReminderTime(reminder, index),
                  ),
                ),
              _RemoveButton(
                key: Key('manage-remove-${reminder.id}'),
                label: _t('हटाएँ', 'Remove'),
                onTap: _busy ? null : () => _deleteReminder(reminder.id),
              ),
            ],
          ),
        ),
      if (snapshot.reminders.isNotEmpty)
        MedButton(
          key: const Key('reminders-disable-all'),
          icon: LucideIcons.bellOff,
          label: _t('सभी रिमाइंडर बंद करें', 'Disable all reminders'),
          kind: MedButtonKind.outline,
          // KNOWN ISSUE #6 (copied): no question, and failures are not handled (MedicineRemindersModal.tsx:121).
          onTap: _busy ? null : () => unawaited(_controller.disableAll().then<void>((_) {}, onError: (Object _) {})),
        ),
      if (_notice.isNotEmpty) _noticeLine(),
    ];
  }
}

class _ScreenHeader extends StatelessWidget {
  const _ScreenHeader({required this.title, required this.subtitle, required this.closeLabel, required this.onClose});

  final String title;
  final String subtitle;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: const BoxDecoration(
        color: VdaColors.slate900,
        border: Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: VdaColors.emerald500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(LucideIcons.bell, size: 22, color: VdaColors.emerald300),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: MedStyles.header)),
                Text(subtitle, style: MedStyles.secondary.copyWith(fontSize: 15)),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: closeLabel,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('reminders-close'),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: const SizedBox(
                width: 56,
                height: 56,
                child: Icon(LucideIcons.x, size: 26, color: VdaColors.slate200),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicineHeading extends StatelessWidget {
  const _MedicineHeading({required this.name, required this.dose, required this.frequency});

  final String name;
  final String dose;
  final String? frequency;

  @override
  Widget build(BuildContext context) {
    final often = frequency;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.pill, size: 22, color: VdaColors.emerald300),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: MedStyles.cardTitle.copyWith(fontSize: 19)),
              Text(often != null && often.isNotEmpty ? '$dose • $often' : dose, style: MedStyles.secondary),
            ],
          ),
        ),
      ],
    );
  }
}

/// A big on/off button with an icon and a word (the PWA uses a small checkbox).
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    super.key,
    required this.on,
    required this.onIcon,
    required this.offIcon,
    required this.label,
    required this.onChanged,
  });

  final bool on;
  final IconData onIcon;
  final IconData offIcon;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = on ? VdaColors.emerald300 : VdaColors.slate300;
    return Semantics(
      toggled: on,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!on),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: on ? VdaColors.emerald500.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? VdaColors.emerald400 : VdaColors.slate600, width: 1.5),
          ),
          child: Row(
            children: [
              Icon(on ? onIcon : offIcon, size: 22, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label, style: MedStyles.button.copyWith(color: color)),
              ),
              Icon(on ? LucideIcons.squareCheckBig : LucideIcons.square, size: 26, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dose time: its label, its picture and word, and a tap to change it.
class _TimeRow extends StatelessWidget {
  const _TimeRow({
    super.key,
    required this.label,
    required this.time,
    required this.texts,
    required this.emptyText,
    required this.onTap,
  });

  final String label;
  final String time;
  final MedicinesTexts texts;
  final String emptyText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final empty = time.isEmpty;
    final value = empty ? emptyText : doseTimeLabel(time, texts.periods, hi: texts.hi);
    return Semantics(
      button: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: VdaColors.slate950,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: empty ? VdaColors.amber400.withValues(alpha: 0.6) : VdaColors.slate700,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              DosePeriodBadge(period: empty ? null : dosePeriodOf(time)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: MedStyles.secondary.copyWith(fontSize: 15)),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 19,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: empty ? VdaColors.amber200 : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(LucideIcons.pencil, size: 20, color: VdaColors.slate400),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Please confirm" for unclear information (MedicineRemindersModal.tsx:106).
class _ConfirmCheck extends StatelessWidget {
  const _ConfirmCheck({super.key, required this.checked, required this.text, required this.onChanged});

  final bool checked;
  final String text;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      label: text,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!checked),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: VdaColors.amber950.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VdaColors.amber400.withValues(alpha: 0.5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(checked ? LucideIcons.squareCheckBig : LucideIcons.square, size: 26, color: VdaColors.amber300),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: MedStyles.secondary.copyWith(color: VdaColors.amber100)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.5 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.trash2, size: 20, color: VdaColors.red300),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label, style: MedStyles.button.copyWith(fontSize: 16, color: VdaColors.red300)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
