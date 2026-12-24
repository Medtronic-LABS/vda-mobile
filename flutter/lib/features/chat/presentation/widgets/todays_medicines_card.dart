import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';

/// The "आज की दवाइयाँ / Today's medicines" card at the top of the chat (PWA VdaTab.tsx:639-677), in the PWA look.
/// It shows while the active prescription has reminders on this phone, with at most 4 doses: each with Taken,
/// Not taken and Later, and a line saying what was saved.
///
/// The busy row and the saved line belong to the card, as they belong to the chat tab in the PWA
/// (VdaTab.tsx:93-94), so they start empty each time the chat tab opens.
///
/// KNOWN ISSUE #60 (copied): switched-off reminders are listed too, and their buttons fail without a word;
/// "बाद में / Later" always promises a reminder in 15 minutes, even when none is set; any failure shows nothing.
class TodaysMedicinesCard extends StatefulWidget {
  const TodaysMedicinesCard({
    super.key,
    required this.snapshot,
    required this.lang,
    required this.onManage,
    required this.onRecord,
    required this.onSnooze,
  });

  final MedicineReminderSnapshot snapshot;
  final String lang;

  /// "दवा रिमाइंडर / Manage": opens the reminder window, like the Medicines tab (VdaTab.tsx:646).
  final VoidCallback onManage;

  /// Saves Taken or Not taken for one dose (App.tsx:1268-1270).
  final Future<void> Function(String reminderId, String time, AdherenceAction action) onRecord;

  /// "Later": one more reminder in 15 minutes (App.tsx:1272-1274).
  final Future<void> Function(String reminderId, String time) onSnooze;

  /// The reminders the card lists: every reminder of the active prescription (VdaTab.tsx:580-582).
  /// KNOWN ISSUE #60 (copied): switched-off reminders are not left out.
  static List<LocalMedicineReminder> remindersOf(MedicineReminderSnapshot snapshot) {
    final active = snapshot.activePrescription;
    if (active == null) return const [];
    return [
      for (final reminder in snapshot.reminders)
        if (reminder.prescriptionId == active.id) reminder,
    ];
  }

  @override
  State<TodaysMedicinesCard> createState() => _TodaysMedicinesCardState();
}

class _TodaysMedicinesCardState extends State<TodaysMedicinesCard> {
  /// The dose being saved (`medicineActionBusy`): `<reminderId>:<HH:MM>`.
  String? _busy;

  /// The line under the doses (`medicineActionFeedback`).
  String _feedback = '';

  /// VdaTab.tsx:421-435. The line is in the language of the moment of the tap, as in the PWA.
  /// KNOWN ISSUE #60 (copied): a failure (for example Taken on a switched-off reminder) shows nothing.
  Future<void> _record(String reminderId, String time, AdherenceAction action) async {
    final hi = widget.lang == 'hi';
    setState(() {
      _busy = '$reminderId:$time';
      _feedback = '';
    });
    try {
      await widget.onRecord(reminderId, time, action);
      if (!mounted) return;
      final feedback = switch (action) {
        'TAKEN' => hi ? 'दवा लेने की जानकारी इस फोन में सेव हो गई है।' : 'Taken was saved on this device.',
        'SKIPPED' =>
          hi ? 'इस समय की दवा छोड़ने की जानकारी इस फोन में सेव हो गई है।' : 'Skipped was saved on this device.',
        _ => hi ? 'दवा नहीं लेने की जानकारी इस फोन में सेव हो गई है।' : 'Not taken was saved on this device.',
      };
      setState(() => _feedback = feedback);
    } catch (_) {
      // KNOWN ISSUE #60: silent, as in the PWA (no `catch` there).
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// VdaTab.tsx:437-448. KNOWN ISSUE #60 (copied): the promise shows even when no reminder is set (a second
  /// "Later" for the same medicine on the same day, or phone notifications off).
  Future<void> _snooze(String reminderId, String time) async {
    final hi = widget.lang == 'hi';
    setState(() {
      _busy = '$reminderId:$time';
      _feedback = '';
    });
    try {
      await widget.onSnooze(reminderId, time);
      if (!mounted) return;
      setState(
        () => _feedback = hi
            ? 'ठीक है, 15 मिनट बाद एक बार फिर याद दिलाया जाएगा।'
            : 'Okay, we will remind you once more in 15 minutes.',
      );
    } catch (_) {
      // KNOWN ISSUE #60: silent, as in the PWA.
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hi = widget.lang == 'hi';
    final snapshot = widget.snapshot;
    final progress = snapshot.progress;
    // Every reminder time in list order, cut at 4 (VdaTab.tsx:656): later doses do not show here.
    final doses = [
      for (final reminder in TodaysMedicinesCard.remindersOf(snapshot))
        for (final time in reminder.times) (reminder: reminder, time: time),
    ].take(4);

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Medicine reminders',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: VdaColors.emerald950.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.3)),
          boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))], // shadow-sm
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.bell, size: 16, color: VdaColors.emerald400),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      hi ? 'आज की दवाइयाँ' : 'Today’s medicines',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: VdaColors.emerald100),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  child: GestureDetector(
                    key: const Key('todays-medicines-manage'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onManage,
                    child: Text(
                      hi ? 'दवा रिमाइंडर' : 'Manage',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: VdaColors.emerald300,
                        decoration: TextDecoration.underline,
                        decorationColor: VdaColors.emerald300,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              hi
                  ? 'आज ${progress.takenToday}/${progress.scheduledToday} दवा लेने की पुष्टि हुई'
                  : '${progress.takenToday}/${progress.scheduledToday} doses marked taken today',
              style: const TextStyle(fontSize: 11, color: VdaColors.slate300),
            ),
            const SizedBox(height: 8),
            for (final (index, dose) in doses.indexed) ...[
              if (index > 0) const SizedBox(height: 6), // space-y-1.5
              _DoseRow(
                time: dose.time,
                medicineName: dose.reminder.medicineName,
                doseKey: '${dose.reminder.id}:${dose.time}',
                outcome: snapshot.todayOutcomeByKey['${dose.reminder.id}:${dose.time}'],
                busy: _busy == '${dose.reminder.id}:${dose.time}',
                hi: hi,
                onRecord: (action) => _record(dose.reminder.id, dose.time, action),
                onSnooze: () => _snooze(dose.reminder.id, dose.time),
              ),
            ],
            if (_feedback.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _feedback,
                key: const Key('todays-medicines-feedback'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: VdaColors.emerald200),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One dose (VdaTab.tsx:660-671): time, ✓ or ○ with the medicine name, and the buttons. Only Taken and Not
/// taken are offered; the PWA has words for Skip but no button for it.
class _DoseRow extends StatelessWidget {
  const _DoseRow({
    required this.time,
    required this.medicineName,
    required this.doseKey,
    required this.outcome,
    required this.busy,
    required this.hi,
    required this.onRecord,
    required this.onSnooze,
  });

  final String time;
  final String medicineName;
  final String doseKey;
  final AdherenceAction? outcome;
  final bool busy;
  final bool hi;
  final void Function(AdherenceAction action) onRecord;
  final VoidCallback onSnooze;

  static const _actions = ['TAKEN', 'NOT_TAKEN'];

  String _label(AdherenceAction action) => switch (action) {
    'TAKEN' => hi ? 'ले ली' : 'Taken',
    'SKIPPED' => hi ? 'छोड़ दी' : 'Skip',
    _ => hi ? 'नहीं ली' : 'Not taken',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: VdaColors.slate950.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(
                time,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: VdaColors.emerald300),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${outcome == 'TAKEN' ? '✓ ' : '○ '}$medicineName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VdaColors.slate100),
              ),
            ),
            const SizedBox(width: 8),
            // The buttons keep their width and the name is cut first; on a very narrow phone they wrap, as with
            // the PWA's `flex-wrap`.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: (constraints.maxWidth - 56).clamp(0, double.infinity)),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final action in _actions)
                    _SmallButton(
                      key: Key('todays-medicines-$doseKey-$action'),
                      label: _label(action),
                      selected: outcome == action,
                      enabled: !busy && outcome != action,
                      bold: true,
                      onTap: () => onRecord(action),
                    ),
                  _SmallButton(
                    key: Key('todays-medicines-$doseKey-LATER'),
                    label: hi ? 'बाद में' : 'Later',
                    selected: false,
                    enabled: !busy,
                    bold: false,
                    onTap: onSnooze,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `rounded-md px-2 py-1 text-[10px]`; the saved outcome is green and cannot be tapped again; disabled is faded.
class _SmallButton extends StatelessWidget {
  const _SmallButton({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.bold,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final bool bold;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        excludeSemantics: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? VdaColors.emerald500.withValues(alpha: 0.2) : null,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: selected ? VdaColors.emerald500.withValues(alpha: 0.4) : VdaColors.slate600),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                color: selected ? VdaColors.emerald300 : VdaColors.slate200,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
