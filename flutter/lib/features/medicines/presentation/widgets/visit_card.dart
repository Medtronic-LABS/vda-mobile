import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/medicines/presentation/widgets/medicines_ui.dart';

/// A doctor visit or test from the prescription, from 2 days before its date. After a visit's date it asks "Did
/// you go?" until the patient answers (the server's `/visit`).
class VisitCard extends StatelessWidget {
  const VisitCard({
    super.key,
    required this.texts,
    required this.visit,
    required this.today,
    required this.onAnswer,
    this.busy = false,
    this.enabled = true,
    this.failure,
  });

  final MedicinesTexts texts;
  final TodayVisit visit;

  /// Today, "YYYY-MM-DD".
  final String today;
  final void Function(bool visited) onAnswer;
  final bool busy;
  final bool enabled;
  final MedicinesFailure? failure;

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && !busy;
    final isToday = visit.dueDate == today;
    return MedCard(
      key: Key('visit-${visit.id}'),
      borderColor: isToday || visit.askIfDone ? VdaColors.amber400.withValues(alpha: 0.6) : VdaColors.slate700,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                visit.isTest ? LucideIcons.testTubeDiagonal : LucideIcons.stethoscope,
                size: 24,
                color: VdaColors.sky400,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(visit.isTest ? texts.testTitle : texts.visitTitle, style: MedStyles.cardTitle),
                    const SizedBox(height: 2),
                    Text(
                      texts.visitDate(visit.dueDate, today),
                      style: MedStyles.secondary.copyWith(
                        color: isToday ? VdaColors.amber300 : VdaColors.slate300,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                    if (visit.text case final text?) ...[const SizedBox(height: 4), Text(text, style: MedStyles.body)],
                  ],
                ),
              ),
            ],
          ),
          if (visit.askIfDone) ...[
            const SizedBox(height: 14),
            Text(
              texts.didYouGo,
              style: MedStyles.body.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            if (busy)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(texts.sending, style: MedStyles.secondary),
              ),
            Row(
              children: [
                Expanded(
                  child: MedButton(
                    key: Key('visit-${visit.id}-yes'),
                    icon: LucideIcons.circleCheck,
                    label: texts.yes,
                    onTap: canTap ? () => onAnswer(true) : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MedButton(
                    key: Key('visit-${visit.id}-no'),
                    icon: LucideIcons.circleX,
                    label: texts.no,
                    kind: MedButtonKind.outline,
                    onTap: canTap ? () => onAnswer(false) : null,
                  ),
                ),
              ],
            ),
          ],
          if (failure case final failure?) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                texts.failure(failure),
                key: Key('visit-${visit.id}-failed'),
                style: MedStyles.secondary.copyWith(color: VdaColors.amber300),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
