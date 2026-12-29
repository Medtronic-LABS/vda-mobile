import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/medicines_ui.dart';

/// Opens the phone's time picker and returns "HH:MM", or null when the patient cancels.
typedef ClockPicker = Future<String?> Function(BuildContext context, String current);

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

/// Opens the reminder-times screen over the app. True when the times were saved.
Future<bool> openReminderTimesScreen(BuildContext context, {ClockPicker? pickTime}) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: VdaColors.slate950,
          body: SafeArea(child: ReminderTimesScreen(pickTime: pickTime)),
        ),
      ),
    ) ??
    false;

/// The patient chooses when each time of day's reminder comes (`POST /rx/patient/reminder-times`). Only the times
/// of day with medicines are shown. A few usual times are one tap; "Other time" opens the phone's clock. The
/// prescription itself never changes.
class ReminderTimesScreen extends ConsumerStatefulWidget {
  const ReminderTimesScreen({super.key, ClockPicker? pickTime}) : pickTime = pickTime ?? _showClockPicker;

  final ClockPicker pickTime;

  /// The usual times offered for each time of day.
  static const presets = {
    DoseSlot.morning: ['06:00', '07:00', '08:00', '09:00', '10:00'],
    DoseSlot.afternoon: ['12:00', '13:00', '14:00', '15:00'],
    DoseSlot.night: ['19:00', '20:00', '21:00', '22:00'],
    DoseSlot.any: ['08:00', '09:00', '10:00', '12:00', '18:00', '20:00'],
  };

  @override
  ConsumerState<ReminderTimesScreen> createState() => _ReminderTimesScreenState();
}

class _ReminderTimesScreenState extends ConsumerState<ReminderTimesScreen> {
  late final Map<DoseSlot, String> _times;
  late final List<DoseSlot> _slots;
  bool _saving = false;
  MedicinesFailure? _failure;

  @override
  void initState() {
    super.initState();
    final plan = ref.read(medicinesControllerProvider).plan;
    _slots = plan?.usedSlots ?? const [];
    _times = {for (final slot in _slots) slot: plan?.times[slot] ?? ReminderTimesScreen.presets[slot]![1]};
  }

  Future<void> _pickOther(DoseSlot slot) async {
    final picked = await widget.pickTime(context, _times[slot]!);
    if (picked != null && mounted) setState(() => _times[slot] = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await ref.read(medicinesControllerProvider.notifier).saveReminderTimes(Map.of(_times));
      if (mounted) Navigator.of(context).pop(true);
    } on MedicinesException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = error.failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = medicinesTextsFor(ref.watch(languageProvider));
    return ListView(
      key: const Key('reminder-times'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Semantics(
              button: true,
              label: texts.back,
              excludeSemantics: true,
              child: GestureDetector(
                key: const Key('reminder-times-back'),
                behavior: HitTestBehavior.opaque,
                onTap: _saving ? null : () => Navigator.of(context).pop(false),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(LucideIcons.arrowLeft, size: 24, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(header: true, child: Text(texts.timesTitle, style: MedStyles.header)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(texts.timesIntro, style: MedStyles.body),
        const SizedBox(height: 16),
        for (final slot in _slots) ...[
          _SlotTimes(
            texts: texts,
            slot: slot,
            chosen: _times[slot]!,
            enabled: !_saving,
            onChoose: (time) => setState(() => _times[slot] = time),
            onOther: () => _pickOther(slot),
          ),
          const SizedBox(height: 14),
        ],
        if (_failure case final failure?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              texts.timesFailure(failure),
              key: const Key('reminder-times-failed'),
              style: MedStyles.secondary.copyWith(color: VdaColors.amber300),
            ),
          ),
          const SizedBox(height: 12),
        ],
        MedButton(
          key: const Key('reminder-times-save'),
          icon: LucideIcons.check,
          label: _saving ? texts.saving : texts.save,
          onTap: _saving || _slots.isEmpty ? null : _save,
        ),
      ],
    );
  }
}

class _SlotTimes extends StatelessWidget {
  const _SlotTimes({
    required this.texts,
    required this.slot,
    required this.chosen,
    required this.enabled,
    required this.onChoose,
    required this.onOther,
  });

  final MedicinesTexts texts;
  final DoseSlot slot;
  final String chosen;
  final bool enabled;
  final ValueChanged<String> onChoose;
  final VoidCallback onOther;

  @override
  Widget build(BuildContext context) {
    final presets = ReminderTimesScreen.presets[slot]!;
    final other = !presets.contains(chosen);
    return MedCard(
      key: Key('times-${slot.wire}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SlotBadge(slot: slot),
              const SizedBox(width: 12),
              Expanded(child: Text(texts.slot(slot), style: MedStyles.cardTitle)),
              Text(
                texts.clock(chosen),
                key: Key('times-${slot.wire}-chosen'),
                style: MedStyles.cardTitle.copyWith(color: VdaColors.emerald300),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final time in presets)
                _Chip(
                  key: Key('times-${slot.wire}-$time'),
                  label: texts.clock(time),
                  selected: time == chosen,
                  onTap: enabled ? () => onChoose(time) : null,
                ),
              _Chip(
                key: Key('times-${slot.wire}-other'),
                label: other ? '${texts.otherTime}: ${texts.clock(chosen)}' : texts.otherTime,
                icon: LucideIcons.clock,
                selected: other,
                onTap: enabled ? onOther : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? VdaColors.slate950 : VdaColors.slate100;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? VdaColors.emerald400 : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? VdaColors.emerald400 : VdaColors.slate500, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon case final icon?) ...[Icon(icon, size: 18, color: foreground), const SizedBox(width: 6)],
              Text(label, style: MedStyles.button.copyWith(color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}
