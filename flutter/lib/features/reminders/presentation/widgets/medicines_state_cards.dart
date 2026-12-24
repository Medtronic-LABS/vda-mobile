import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';

/// The Medicines tab's other cards, in the order the PWA shows them (RemindersTab.tsx:214-389). Same texts and
/// conditions; NEW DESIGN sizes and icons (see parity/design_deviations.md).

/// The amber note when the reminders could not reach the chat backend (RemindersTab.tsx:214-218).
class SyncErrorNote extends StatelessWidget {
  const SyncErrorNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: MedCard(
        key: const Key('medicines-sync-error'),
        color: VdaColors.amber950.withValues(alpha: 0.35),
        borderColor: VdaColors.amber400.withValues(alpha: 0.4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.cloudOff, size: 22, color: VdaColors.amber300),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: MedStyles.secondary.copyWith(color: VdaColors.amber100)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The red card after a rejection or a request for a clearer photo (RemindersTab.tsx:219-239).
class DecisionGuidanceCard extends StatelessWidget {
  const DecisionGuidanceCard({
    super.key,
    required this.texts,
    required this.verificationStatus,
    required this.reason,
    required this.onResubmit,
  });

  final MedicinesTexts texts;
  final String verificationStatus;
  final String? reason;
  final VoidCallback onResubmit;

  @override
  Widget build(BuildContext context) {
    final resubmit = verificationStatus == 'NEEDS_RESUBMISSION';
    final reasonText = reason;
    return Semantics(
      liveRegion: true,
      child: MedCard(
        key: const Key('medicines-decision-card'),
        color: VdaColors.red950.withValues(alpha: 0.4),
        borderColor: VdaColors.red500.withValues(alpha: 0.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(resubmit ? LucideIcons.camera : LucideIcons.circleAlert, size: 26, color: VdaColors.red300),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        resubmit ? texts.resubmitTitle : texts.rejectedTitle,
                        style: MedStyles.cardTitle.copyWith(color: VdaColors.red100),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        reasonText != null && reasonText.isNotEmpty
                            ? reasonText
                            : (resubmit ? texts.resubmitFallback : texts.rejectedFallback),
                        style: MedStyles.body,
                      ),
                      const SizedBox(height: 8),
                      Text(resubmit ? texts.resubmitGuidance : texts.rejectedGuidance, style: MedStyles.secondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MedButton(
              key: const Key('medicines-submit-again'),
              icon: LucideIcons.upload,
              label: texts.submitAgain,
              onTap: onResubmit,
            ),
          ],
        ),
      ),
    );
  }
}

/// The read-only card for a prescription the AI has read but a health worker has not checked yet
/// (RemindersTab.tsx:240-281). No reminder actions here.
class PendingExtractionCard extends StatelessWidget {
  const PendingExtractionCard({super.key, required this.texts, required this.submission});

  final MedicinesTexts texts;
  final PrescriptionSubmission submission;

  @override
  Widget build(BuildContext context) {
    final medicines = submission.medications ?? const <ExtractedMedicine>[];
    final tests = submission.investigations ?? const <ExtractedInvestigation>[];
    const amberText = TextStyle(fontSize: 16, height: 1.4, color: VdaColors.amber100);
    return Semantics(
      liveRegion: true,
      label: 'Pending prescription extraction',
      child: MedCard(
        key: const Key('medicines-pending-extraction'),
        color: VdaColors.amber950.withValues(alpha: 0.3),
        borderColor: VdaColors.amber400.withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.clock, size: 22, color: VdaColors.amber300),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(texts.pendingTitle, style: MedStyles.cardTitle.copyWith(color: VdaColors.amber200)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            MedTag(icon: LucideIcons.hourglass, label: texts.pendingStatus, color: VdaColors.amber300),
            if (submission.extractionStatus == 'REVIEW_REQUIRED') ...[
              const SizedBox(height: 10),
              Text(texts.pendingUnclear, style: amberText),
            ],
            if (medicines.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(texts.medicinesLabel, style: MedStyles.secondary.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (final medicine in medicines)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: VdaColors.slate950.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: VdaColors.amber500.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(medicine.name, style: MedStyles.cardTitle.copyWith(fontSize: 17)),
                      for (final detail in [medicine.strength, medicine.frequency, medicine.timing])
                        if (detail != null && detail.isNotEmpty) Text(detail, style: MedStyles.secondary),
                      if (medicine.uncertain)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.circleHelp, size: 16, color: VdaColors.amber300),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  texts.unclearMedicine,
                                  style: const TextStyle(fontSize: 15, height: 1.3, color: VdaColors.amber200),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
            if (tests.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(texts.testsLabel, style: MedStyles.secondary.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final test in tests)
                Text('• ${test.name}${test.uncertain ? texts.unclearTest : ''}', style: MedStyles.body),
            ],
            if (medicines.isEmpty && tests.isEmpty) ...[
              const SizedBox(height: 10),
              Text(texts.nothingRead, style: MedStyles.secondary),
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.info, size: 18, color: VdaColors.slate300),
                const SizedBox(width: 8),
                Expanded(child: Text(texts.aiDisclaimer, style: MedStyles.secondary.copyWith(fontSize: 15))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The amber card when notifications are not allowed (RemindersTab.tsx:318-332). No button when the phone cannot
/// schedule them at all ("unavailable").
class NotificationCallout extends StatelessWidget {
  const NotificationCallout({super.key, required this.texts, required this.permission, required this.onEnable});

  final MedicinesTexts texts;
  final NotificationPermissionState permission;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final unavailable = permission == 'unavailable';
    return MedCard(
      key: const Key('medicines-notification-callout'),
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
                  unavailable ? texts.notificationsUnavailable : texts.notificationsOff,
                  style: MedStyles.secondary.copyWith(color: VdaColors.amber100),
                ),
              ),
            ],
          ),
          if (!unavailable) ...[
            const SizedBox(height: 12),
            MedButton(
              key: const Key('medicines-enable-notifications'),
              icon: LucideIcons.bellRing,
              label: texts.enableNotifications,
              kind: MedButtonKind.warning,
              onTap: onEnable,
            ),
          ],
        ],
      ),
    );
  }
}

/// A verified plan with no reminder times yet (RemindersTab.tsx:335-364).
class VerifiedNoRemindersCard extends StatelessWidget {
  const VerifiedNoRemindersCard({
    super.key,
    required this.texts,
    required this.prescription,
    required this.onConfigure,
  });

  final MedicinesTexts texts;
  final LocalPrescription prescription;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('medicines-verified-no-reminders'),
      borderColor: VdaColors.emerald500.withValues(alpha: 0.4),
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
                child: const Icon(LucideIcons.shieldCheck, size: 24, color: VdaColors.emerald400),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texts.verifiedPrescription, style: MedStyles.cardTitle.copyWith(color: VdaColors.emerald100)),
                    const SizedBox(height: 4),
                    Text(texts.verifiedNoReminders, style: MedStyles.secondary),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final medicine in prescription.medicines)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: VdaColors.slate950.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: VdaColors.slate800),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.pill, size: 20, color: VdaColors.emerald400),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(medicine.medicineName, style: MedStyles.cardTitle),
                        Text(
                          '${medicine.dosageText}'
                          '${medicine.frequency != null && medicine.frequency!.isNotEmpty ? ' • ${medicine.frequency}' : ''}',
                          style: MedStyles.secondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          MedButton(
            key: const Key('medicines-configure'),
            icon: LucideIcons.bell,
            label: texts.configureReminders,
            onTap: onConfigure,
          ),
        ],
      ),
    );
  }
}

/// Pending with no details to show (RemindersTab.tsx:365-369).
class PendingVerificationCard extends StatelessWidget {
  const PendingVerificationCard({super.key, required this.texts});

  final MedicinesTexts texts;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('medicines-pending-verification'),
      borderColor: VdaColors.amber500.withValues(alpha: 0.4),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(LucideIcons.clock, size: 32, color: VdaColors.amber400),
          const SizedBox(height: 12),
          Text(
            texts.pendingVerification,
            textAlign: TextAlign.center,
            style: MedStyles.body.copyWith(color: VdaColors.amber100),
          ),
        ],
      ),
    );
  }
}

/// No reminders and nothing pending (RemindersTab.tsx:370-389).
class MedicinesEmptyState extends StatelessWidget {
  const MedicinesEmptyState({super.key, required this.texts, required this.onUpload});

  final MedicinesTexts texts;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('medicines-empty'),
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(20)),
            child: const Icon(LucideIcons.pill, size: 32, color: VdaColors.slate300),
          ),
          const SizedBox(height: 16),
          Text(texts.noReminders, textAlign: TextAlign.center, style: MedStyles.cardTitle),
          const SizedBox(height: 6),
          Text(texts.noRemindersSub, textAlign: TextAlign.center, style: MedStyles.secondary),
          const SizedBox(height: 20),
          MedButton(
            key: const Key('medicines-empty-upload'),
            icon: LucideIcons.upload,
            label: texts.uploadRx,
            onTap: onUpload,
          ),
        ],
      ),
    );
  }
}
