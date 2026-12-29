import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/medicines_ui.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/slot_card.dart';

/// At the top of the chat: the times of day whose medicines are due now, with the same buttons as the Medicines
/// tab (in place of the earlier "Today's medicines" card built on the phone's reminders). Shown only while
/// something is due.
class DueNowCard extends ConsumerWidget {
  const DueNowCard({super.key, required this.onOpenMedicines});

  /// "See all medicines": the Medicines tab.
  final VoidCallback onOpenMedicines;

  /// The times of day due now, in time order (empty when nothing is due or nothing is loaded).
  static List<TodaySlot> dueSlots(MedicinesState state) => [
    for (final slot in state.today?.slots ?? const <TodaySlot>[])
      if (slot.dueNow) slot,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final texts = medicinesTextsFor(ref.watch(languageProvider));
    final state = ref.watch(medicinesControllerProvider);
    final due = dueSlots(state);
    if (due.isEmpty) return const SizedBox.shrink();
    final busy = state.busySlot != null || state.busyVisit != null;
    return Column(
      key: const Key('chat-due-now'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slot in due) ...[
          SlotCard(
            texts: texts,
            slot: slot,
            busy: state.busySlot == slot.slot,
            enabled: !busy,
            failure: state.failedSlot == slot.slot ? state.answerFailure : null,
            onAnswer: (response) {
              if (response == DoseResponse.taken) ref.read(chimePlayerProvider).play('success');
              unawaited(ref.read(medicinesControllerProvider.notifier).answer(slot.slot, response));
            },
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            button: true,
            label: texts.seeMedicines,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('chat-due-now-open'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpenMedicines,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(texts.seeMedicines, style: MedStyles.secondary.copyWith(color: VdaColors.emerald300)),
                    const SizedBox(width: 6),
                    const Icon(LucideIcons.chevronRight, size: 18, color: VdaColors.emerald300),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
