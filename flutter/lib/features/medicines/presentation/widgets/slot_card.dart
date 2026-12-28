import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/medicines_ui.dart';

/// One time of day today: its medicines, the patient's answer, and the three big buttons. One answer covers every
/// medicine of that time (the server's `/dose/slot`). The buttons stay, so a wrong answer can be changed; the
/// chosen one is filled.
class SlotCard extends StatelessWidget {
  const SlotCard({
    super.key,
    required this.texts,
    required this.slot,
    required this.onAnswer,
    this.busy = false,
    this.enabled = true,
    this.failure,
  });

  final MedicinesTexts texts;
  final TodaySlot slot;
  final void Function(DoseResponse response) onAnswer;

  /// This card's answer is being sent.
  final bool busy;

  /// False while another answer is being sent.
  final bool enabled;

  /// Why this card's last answer failed.
  final MedicinesFailure? failure;

  @override
  Widget build(BuildContext context) {
    final response = slot.response;
    final border = slot.taken
        ? VdaColors.emerald500.withValues(alpha: 0.6)
        : slot.dueNow
        ? VdaColors.amber400.withValues(alpha: 0.7)
        : VdaColors.slate700;
    final canTap = enabled && !busy;
    return MedCard(
      key: Key('slot-${slot.slot.wire}'),
      borderColor: border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SlotBadge(slot: slot.slot),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(texts.slotAt(slot.slot, slot.time), style: MedStyles.cardTitle),
                ),
              ),
            ],
          ),
          if (_statusTag(response) case final tag?) ...[const SizedBox(height: 10), tag],
          const SizedBox(height: 12),
          for (final dose in slot.doses) _DoseLine(texts: texts, dose: dose),
          const SizedBox(height: 8),
          if (busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(texts.sending, key: const Key('slot-sending'), style: MedStyles.secondary),
            ),
          MedButton(
            key: Key('slot-${slot.slot.wire}-taken'),
            icon: LucideIcons.circleCheck,
            label: texts.taken,
            kind: response == DoseResponse.taken ? MedButtonKind.primary : MedButtonKind.outline,
            onTap: canTap ? () => onAnswer(DoseResponse.taken) : null,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: MedButton(
                  key: Key('slot-${slot.slot.wire}-later'),
                  icon: LucideIcons.hourglass,
                  label: texts.later,
                  kind: response == DoseResponse.later ? MedButtonKind.warning : MedButtonKind.outline,
                  onTap: canTap ? () => onAnswer(DoseResponse.later) : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MedButton(
                  key: Key('slot-${slot.slot.wire}-not-taken'),
                  icon: LucideIcons.circleX,
                  label: texts.notTaken,
                  kind: response == DoseResponse.notTaken ? MedButtonKind.warning : MedButtonKind.outline,
                  onTap: canTap ? () => onAnswer(DoseResponse.notTaken) : null,
                ),
              ),
            ],
          ),
          if (failure case final failure?) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                texts.failure(failure),
                key: Key('slot-${slot.slot.wire}-failed'),
                style: MedStyles.secondary.copyWith(color: VdaColors.amber300),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _statusTag(DoseResponse? response) {
    if (response != null) {
      final (icon, color) = switch (response) {
        DoseResponse.taken => (LucideIcons.circleCheck, VdaColors.emerald300),
        DoseResponse.later => (LucideIcons.hourglass, VdaColors.amber300),
        DoseResponse.notTaken => (LucideIcons.circleX, VdaColors.amber300),
      };
      return MedTag(
        key: Key('slot-${slot.slot.wire}-answer'),
        icon: icon,
        label: texts.response(response),
        color: color,
      );
    }
    if (slot.dueNow) {
      return MedTag(
        key: Key('slot-${slot.slot.wire}-due'),
        icon: LucideIcons.bellRing,
        label: texts.dueNow,
        color: VdaColors.amber300,
      );
    }
    return null;
  }
}

class _DoseLine extends StatelessWidget {
  const _DoseLine({required this.texts, required this.dose});

  final MedicinesTexts texts;
  final TodayDose dose;

  @override
  Widget build(BuildContext context) {
    final details = [texts.dose(dose.amount, dose.unit), ?texts.food(dose.food)].where((part) => part.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(LucideIcons.pill, size: 18, color: VdaColors.emerald300),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  MedicinesTexts.nameWithStrength(dose.name, dose.strength),
                  style: MedStyles.body.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                if (details.isNotEmpty) Text(details.join(' · '), style: MedStyles.secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
