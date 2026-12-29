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
import 'package:sehat_saathi/features/medicines/presentation/reminder_times_screen.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/medicines_ui.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/slot_card.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/visit_card.dart';

/// The Medicines tab once a prescription is approved: today's medicines per time of day with Taken / Later / Not
/// taken, visit and test cards, the medicine list from the ANM-checked prescription, and the reminder times. All of
/// it comes from the server's plan (`/rx/patient/plan` and `/today`); the look is the Gaps 4 design (big text and
/// buttons, a picture for each time of day).
class MedicinesTab extends ConsumerStatefulWidget {
  const MedicinesTab({super.key, required this.onSendPrescription, this.pickTime});

  /// "Send a new prescription": the prescription photo screen.
  final VoidCallback onSendPrescription;

  /// The clock picker of the reminder-times screen (tests give their own).
  final ClockPicker? pickTime;

  @override
  ConsumerState<MedicinesTab> createState() => _MedicinesTabState();
}

class _MedicinesTabState extends ConsumerState<MedicinesTab> {
  MedicinesController get _controller => ref.read(medicinesControllerProvider.notifier);

  Future<void> _openTimes() async {
    final saved = await openReminderTimesScreen(context, pickTime: widget.pickTime);
    if (!saved || !mounted) return;
    // A short notice wherever the patient is in the list (the times button may be at its end); read out by
    // screen readers, and gone by itself.
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        key: const Key('medicines-times-saved'),
        content: Text(medicinesTextsFor(ref.read(languageProvider)).timesSaved),
      ),
    );
  }

  void _answer(DoseSlot slot, DoseResponse response) {
    // The success chime for "Taken", as the earlier Medicines tab did.
    if (response == DoseResponse.taken) ref.read(chimePlayerProvider).play('success');
    unawaited(_controller.answer(slot, response));
  }

  @override
  Widget build(BuildContext context) {
    final texts = medicinesTextsFor(ref.watch(languageProvider));
    final state = ref.watch(medicinesControllerProvider);
    final plan = state.plan;
    final today = state.today;
    final canChooseTimes = plan != null && plan.usedSlots.isNotEmpty;

    final List<Widget> children;
    if (today == null || plan == null) {
      children = [
        if (state.failure != null && !state.loading)
          _LoadFailed(texts: texts, onRetry: () => unawaited(_controller.load()))
        else
          Text(texts.loading, key: const Key('medicines-loading'), style: MedStyles.secondary),
      ];
    } else if (!plan.approved) {
      children = [
        Text(texts.noPlan, key: const Key('medicines-no-plan'), style: MedStyles.body),
        MedButton(
          key: const Key('medicines-retry'),
          icon: LucideIcons.refreshCw,
          label: texts.tryAgain,
          kind: MedButtonKind.outline,
          onTap: state.loading ? null : () => unawaited(_controller.load()),
        ),
      ];
    } else {
      final slots = today.slots;
      final busy = state.busySlot != null || state.busyVisit != null;
      children = [
        if (state.failure != null && !state.loading)
          _LoadFailed(texts: texts, onRetry: () => unawaited(_controller.load()), compact: true),
        if (today.needsTimes && canChooseTimes) _NeedsTimesCard(texts: texts, plan: plan, onChoose: _openTimes),
        _SectionTitle(text: '${texts.today} · ${MedicinesTexts.shortDate(today.day)}'),
        if (slots.isEmpty)
          Text(texts.noMedicinesToday, key: const Key('medicines-none-today'), style: MedStyles.body)
        else ...[
          if (slots.every((slot) => slot.taken))
            MedTag(
              key: const Key('medicines-all-taken'),
              icon: LucideIcons.circleCheck,
              label: texts.allTaken,
              color: VdaColors.emerald300,
            ),
          for (final slot in slots)
            SlotCard(
              texts: texts,
              slot: slot,
              busy: state.busySlot == slot.slot,
              enabled: !busy,
              failure: state.failedSlot == slot.slot ? state.answerFailure : null,
              onAnswer: (response) => _answer(slot.slot, response),
            ),
        ],
        for (final visit in today.shownVisits)
          VisitCard(
            texts: texts,
            visit: visit,
            today: today.day,
            busy: state.busyVisit == visit.id,
            enabled: !busy,
            failure: state.failedVisit == visit.id ? state.answerFailure : null,
            onAnswer: (visited) => unawaited(_controller.answerVisit(visit.id, visited: visited)),
          ),
        _SectionTitle(text: texts.myMedicines),
        _CheckedBy(texts: texts),
        for (final medicine in plan.medicines) _PlanMedicineCard(texts: texts, medicine: medicine),
        if (plan.asNeeded.isNotEmpty) _AsNeededCard(texts: texts, medicines: plan.asNeeded),
        if (_upcoming(plan, today) case final upcoming when upcoming.isNotEmpty)
          _UpcomingCard(texts: texts, followups: upcoming),
        if (canChooseTimes)
          MedButton(
            key: const Key('medicines-change-times'),
            icon: LucideIcons.bellRing,
            label: texts.changeTimes,
            kind: MedButtonKind.outline,
            onTap: _openTimes,
          ),
        MedButton(
          key: const Key('medicines-send-prescription'),
          icon: LucideIcons.camera,
          label: texts.sendNewPrescription,
          kind: MedButtonKind.outline,
          onTap: widget.onSendPrescription,
        ),
      ];
    }

    return ColoredBox(
      color: VdaColors.slate950,
      child: Column(
        children: [
          _Header(title: texts.title),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _controller.load,
              child: ListView(
                key: const Key('medicines-list'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                children: [
                  for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Visits and tests later than the cards shown today, not answered yet, by date.
  static List<PlanFollowup> _upcoming(MedicinePlan plan, MedicinesToday today) {
    final shown = {for (final visit in today.visits) visit.id};
    return [
      for (final followup in plan.followups)
        if (!shown.contains(followup.id) && followup.dueDate.compareTo(today.day) > 0) followup,
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            const Icon(LucideIcons.pill, size: 24, color: VdaColors.emerald400),
            const SizedBox(width: 8),
            Flexible(child: Text(title, style: MedStyles.header)),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: MedStyles.header),
    ),
  );
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.texts, required this.onRetry, this.compact = false});

  final MedicinesTexts texts;
  final VoidCallback onRetry;

  /// Over medicines already shown: a line and a small button.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('medicines-load-failed'),
      borderColor: VdaColors.amber400.withValues(alpha: 0.5),
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(texts.loadFailed, style: MedStyles.body)),
          const SizedBox(height: 12),
          MedButton(
            key: const Key('medicines-retry'),
            icon: LucideIcons.refreshCw,
            label: texts.tryAgain,
            kind: MedButtonKind.outline,
            expand: !compact,
            onTap: onRetry,
          ),
        ],
      ),
    );
  }
}

class _NeedsTimesCard extends StatelessWidget {
  const _NeedsTimesCard({required this.texts, required this.plan, required this.onChoose});

  final MedicinesTexts texts;
  final MedicinePlan plan;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('medicines-needs-times'),
      borderColor: VdaColors.emerald500.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.bellRing, size: 24, color: VdaColors.emerald300),
              const SizedBox(width: 12),
              Expanded(child: Text(texts.needsTimesTitle, style: MedStyles.cardTitle)),
            ],
          ),
          const SizedBox(height: 8),
          Text(texts.needsTimesBody, style: MedStyles.body),
          const SizedBox(height: 4),
          for (final slot in plan.usedSlots)
            if (plan.times[slot] case final time?) Text('• ${texts.slotAt(slot, time)}', style: MedStyles.body),
          const SizedBox(height: 12),
          MedButton(
            key: const Key('medicines-choose-times'),
            icon: LucideIcons.clock,
            label: texts.chooseTimes,
            onTap: onChoose,
          ),
        ],
      ),
    );
  }
}

class _CheckedBy extends StatelessWidget {
  const _CheckedBy({required this.texts});

  final MedicinesTexts texts;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(LucideIcons.shieldCheck, size: 20, color: VdaColors.emerald400),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            texts.checkedBy,
            style: MedStyles.secondary.copyWith(fontWeight: FontWeight.w700, color: VdaColors.emerald200),
          ),
        ),
      ],
    );
  }
}

class _PlanMedicineCard extends StatelessWidget {
  const _PlanMedicineCard({required this.texts, required this.medicine});

  final MedicinesTexts texts;
  final PlanMedicine medicine;

  @override
  Widget build(BuildContext context) {
    final when = [
      for (final slot in DoseSlot.values)
        if (medicine.slots[slot] case final amount?)
          [texts.slot(slot), texts.dose(amount, medicine.unit)].where((part) => part.isNotEmpty).join(': '),
    ];
    final details = [
      ?texts.food(medicine.food),
      if (medicine.weekly) texts.weekly,
      if (medicine.until case final until?) texts.until(until),
    ];
    return MedCard(
      key: Key('plan-medicine-${medicine.lineId}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.pill, size: 22, color: VdaColors.emerald300),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(MedicinesTexts.nameWithStrength(medicine.name, medicine.strength), style: MedStyles.cardTitle),
                if (when.isNotEmpty) ...[const SizedBox(height: 4), Text(when.join(', '), style: MedStyles.body)],
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details.join(' · '), style: MedStyles.secondary),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AsNeededCard extends StatelessWidget {
  const _AsNeededCard({required this.texts, required this.medicines});

  final MedicinesTexts texts;
  final List<PlanMedicine> medicines;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('plan-as-needed'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(texts.whenNeeded, style: MedStyles.cardTitle),
          const SizedBox(height: 4),
          Text(texts.whenNeededNote, style: MedStyles.secondary),
          const SizedBox(height: 8),
          for (final medicine in medicines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  '• ${MedicinesTexts.nameWithStrength(medicine.name, medicine.strength)}',
                  ?texts.food(medicine.food),
                ].join(' · '),
                style: MedStyles.body,
              ),
            ),
        ],
      ),
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.texts, required this.followups});

  final MedicinesTexts texts;
  final List<PlanFollowup> followups;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('plan-upcoming'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(texts.upcoming, style: MedStyles.cardTitle),
          const SizedBox(height: 4),
          for (final followup in followups)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    followup.isTest ? LucideIcons.testTubeDiagonal : LucideIcons.stethoscope,
                    size: 20,
                    color: VdaColors.sky400,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      [
                        followup.isTest ? texts.testTitle : texts.visitTitle,
                        MedicinesTexts.shortDate(followup.dueDate),
                        ?followup.text,
                      ].join(' · '),
                      style: MedStyles.body,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
