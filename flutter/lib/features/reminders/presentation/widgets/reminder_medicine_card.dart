import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';

/// One reminder in the list (RemindersTab.tsx:392-463): the medicine, its delete button, and a row per dose time
/// with Taken, Not taken and Later.
///
/// NEW DESIGN (Gaps 4 rows 25, 28, 51, 54): bigger text, a dose-time picture and word for each time, 64 dp dose
/// buttons with an icon and a word, a word on the delete button, and an "Off" tag for a switched-off reminder.
class ReminderMedicineCard extends StatelessWidget {
  const ReminderMedicineCard({
    super.key,
    required this.texts,
    required this.reminder,
    required this.outcomes,
    required this.busyKey,
    required this.onRecord,
    required this.onSnooze,
    required this.onDelete,
  });

  final MedicinesTexts texts;
  final LocalMedicineReminder reminder;

  /// Today's saved outcome per `<reminderId>:<HH:MM>`.
  final Map<String, AdherenceAction> outcomes;

  /// The action running now: a `<reminderId>:<HH:MM>` dose key or a reminder id (PWA `busyAction`).
  final String? busyKey;
  final void Function(String time, AdherenceAction action) onRecord;
  final void Function(String time) onSnooze;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dose = reminder.dosageText.isEmpty ? MedicinesTexts.asPrescribed : reminder.dosageText;
    final frequency = reminder.frequency;
    return MedCard(
      key: Key('reminder-card-${reminder.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: VdaColors.emerald500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(LucideIcons.pill, size: 22, color: VdaColors.emerald400),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reminder.medicineName, style: MedStyles.cardTitle.copyWith(fontSize: 19)),
                    const SizedBox(height: 2),
                    Text(
                      frequency != null && frequency.isNotEmpty ? '$dose • $frequency' : dose,
                      style: MedStyles.secondary,
                    ),
                    if (!reminder.active) ...[
                      const SizedBox(height: 8),
                      MedTag(icon: LucideIcons.bellOff, label: texts.reminderOff, color: VdaColors.slate300),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _DeleteButton(
                key: Key('reminder-delete-${reminder.id}'),
                label: texts.remove,
                onTap: busyKey == reminder.id ? null : onDelete,
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final time in reminder.times)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DoseRow(
                texts: texts,
                reminderId: reminder.id,
                time: time,
                outcome: outcomes['${reminder.id}:$time'],
                busy: busyKey == '${reminder.id}:$time',
                onRecord: (action) => onRecord(time, action),
                onSnooze: () => onSnooze(time),
              ),
            ),
        ],
      ),
    );
  }
}

class _DeleteButton extends StatelessWidget {
  const _DeleteButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      // NEW DESIGN: the visible word (the PWA has only an English title, "Delete reminder", RemindersTab.tsx:416).
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.trash2, size: 20, color: VdaColors.slate400),
                const SizedBox(height: 4),
                Text(label, style: const TextStyle(fontSize: 13, height: 1.2, color: VdaColors.slate400)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DoseRow extends StatelessWidget {
  const _DoseRow({
    required this.texts,
    required this.reminderId,
    required this.time,
    required this.outcome,
    required this.busy,
    required this.onRecord,
    required this.onSnooze,
  });

  final MedicinesTexts texts;
  final String reminderId;
  final String time;
  final AdherenceAction? outcome;
  final bool busy;
  final void Function(AdherenceAction action) onRecord;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final borderColor = switch (outcome) {
      'TAKEN' => VdaColors.emerald500.withValues(alpha: 0.6),
      'NOT_TAKEN' || 'SKIPPED' => VdaColors.red400.withValues(alpha: 0.5),
      _ => VdaColors.slate800,
    };
    return Container(
      key: Key('dose-row-$reminderId-$time'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.slate950,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: outcome == null ? 1 : 1.5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              DosePeriodBadge(period: dosePeriodOf(time)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  doseTimeLabel(time, texts.periods, hi: texts.hi),
                  style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // As in the PWA, a saved outcome cannot be tapped again, and nothing can be tapped while busy.
              for (final (action, icon, label) in [
                ('TAKEN', LucideIcons.circleCheckBig, texts.taken),
                ('NOT_TAKEN', LucideIcons.circleX, texts.notTaken),
              ]) ...[
                Expanded(
                  child: _DoseButton(
                    key: Key('dose-$action-$reminderId-$time'),
                    icon: icon,
                    label: label,
                    chosen: outcome == action,
                    kind: action == 'TAKEN' ? _DoseButtonKind.taken : _DoseButtonKind.notTaken,
                    onTap: outcome == action || busy ? null : () => onRecord(action),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _DoseButton(
                  key: Key('dose-LATER-$reminderId-$time'),
                  icon: LucideIcons.alarmClock,
                  label: texts.later,
                  chosen: false,
                  kind: _DoseButtonKind.later,
                  onTap: busy ? null : onSnooze,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _DoseButtonKind { taken, notTaken, later }

class _DoseButton extends StatelessWidget {
  const _DoseButton({
    super.key,
    required this.icon,
    required this.label,
    required this.chosen,
    required this.kind,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool chosen;
  final _DoseButtonKind kind;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color border, Color foreground) = switch ((kind, chosen)) {
      (_DoseButtonKind.taken, true) => (VdaColors.emerald500, VdaColors.emerald500, VdaColors.slate950),
      (_DoseButtonKind.taken, false) => (
        VdaColors.emerald500.withValues(alpha: 0.08),
        VdaColors.emerald400,
        VdaColors.emerald300,
      ),
      (_DoseButtonKind.notTaken, true) => (VdaColors.red900, VdaColors.red400, VdaColors.red100),
      (_DoseButtonKind.notTaken, false) => (Colors.transparent, VdaColors.slate500, VdaColors.slate100),
      (_DoseButtonKind.later, _) => (Colors.transparent, VdaColors.slate600, VdaColors.slate300),
    };
    // A busy row is dimmed; a chosen outcome stays bright although it cannot be tapped again.
    final dimmed = onTap == null && !chosen;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: chosen,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: dimmed ? 0.55 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border, width: 1.5),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 22, color: foreground),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.2, fontWeight: FontWeight.w700, color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
