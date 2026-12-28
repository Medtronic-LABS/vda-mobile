import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/confirm_dialog.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_state_cards.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/reminder_medicine_card.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/today_card.dart';

/// The Medicines tab (PWA vda-mobile/src/components/RemindersTab.tsx).
///
/// Which cards show, their texts, and what every button does are copied from the PWA. The look is the NEW DESIGN
/// from the Gaps 4 research (bigger text and buttons, dose-time pictures, a Today card with a week strip): see
/// parity/design_deviations.md. If the new look is not approved, only the widgets change.
class MedicinesTab extends ConsumerStatefulWidget {
  const MedicinesTab({
    super.key,
    required this.onOpenReminders,
    required this.onSendPrescription,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// "रिमाइंडर समय चुनें" (`openMedicineReminderConfiguration`, App.tsx:1446).
  final VoidCallback onOpenReminders;

  /// "पर्ची अपलोड करें", "दूसरी पर्ची अपलोड करें" and the header's upload button: the prescription photo screen
  /// (25 Dec 2026; in the PWA these opened the reminder window or went back to the chat).
  final VoidCallback onSendPrescription;

  final DateTime Function() _now;

  @override
  ConsumerState<MedicinesTab> createState() => _MedicinesTabState();
}

class _MedicinesTabState extends ConsumerState<MedicinesTab> {
  /// The action running now (PWA `busyAction`): a `<reminderId>:<HH:MM>` dose key or a reminder id.
  String? _busy;

  MedicineRemindersController get _controller => ref.read(medicineRemindersControllerProvider.notifier);

  /// RemindersTab.tsx:147-158. A saved outcome is not saved again. The chime plays before saving.
  /// KNOWN ISSUE #51 (copied): a failure shows nothing.
  Future<void> _record(
    MedicineReminderSnapshot snapshot,
    String reminderId,
    String time,
    AdherenceAction action,
  ) async {
    final key = '$reminderId:$time';
    if (snapshot.todayOutcomeByKey[key] == action) return;
    setState(() => _busy = key);
    ref.read(chimePlayerProvider).play('success');
    try {
      await _controller.recordAdherence(reminderId, time, action);
    } catch (_) {
      // KNOWN ISSUE #51: silent, as in the PWA (for example Taken on a switched-off reminder, known issue #6).
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// RemindersTab.tsx:160-165. KNOWN ISSUE #51 (copied): a second "बाद में" for the same medicine on the same day
  /// fails without a word.
  Future<void> _snooze(String reminderId, String time) async {
    setState(() => _busy = '$reminderId:$time');
    try {
      await _controller.snooze(reminderId, time);
    } catch (_) {
      // KNOWN ISSUE #51: silent, as in the PWA.
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// RemindersTab.tsx:167-175. KNOWN ISSUE #51 (copied): deletes at once, with no question and no undo.
  Future<void> _delete(String reminderId) async {
    setState(() => _busy = reminderId);
    ref.read(chimePlayerProvider).play('start');
    try {
      await _controller.deleteReminder(reminderId);
    } catch (_) {
      // KNOWN ISSUE #51: silent, as in the PWA.
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// RemindersTab.tsx:177-182. KNOWN ISSUE #6 (copied): only switches the reminders off.
  Future<void> _clearAll(MedicinesTexts texts) async {
    final confirmed = await showConfirmDialog(context, texts.confirmClear);
    if (!confirmed || !mounted) return;
    final chime = ref.read(chimePlayerProvider);
    try {
      await _controller.disableAll();
      chime.play('start');
    } catch (_) {
      // Silent, as in the PWA.
    }
  }

  void _enableNotifications() {
    unawaited(_controller.enableNotifications().then<void>((_) {}, onError: (Object _) {}));
  }

  @override
  Widget build(BuildContext context) {
    final texts = medicinesTextsFor(ref.watch(languageProvider));
    final reminders = ref.watch(medicineRemindersControllerProvider);
    final latestSubmission = ref.watch(
      prescriptionStatusControllerProvider.select((status) => status.latestSubmission),
    );
    final snapshot = reminders.snapshot;
    final draft = reminders.draft;

    // RemindersTab.tsx:126-140.
    final active = snapshot.activePrescription;
    final verifiedPrescription = active != null && active.verificationStatus == 'VERIFIED' && active.activePlan
        ? active
        : null;
    final pendingSubmission =
        latestSubmission != null &&
            latestSubmission.id != verifiedPrescription?.id &&
            latestSubmission.hasExtractedDetails &&
            (latestSubmission.verificationStatus == 'PENDING_VERIFICATION' ||
                latestSubmission.verificationStatus == 'UNVERIFIED')
        ? latestSubmission
        : null;
    final verificationStatus = draft?.verificationStatus;
    final isPendingVerification =
        pendingSubmission != null || verificationStatus == 'PENDING_VERIFICATION' || verificationStatus == 'UNVERIFIED';
    final hasDecisionGuidance = verificationStatus == 'REJECTED' || verificationStatus == 'NEEDS_RESUBMISSION';
    final hasConfiguredReminders = snapshot.reminders.isNotEmpty;
    final showEmptyState =
        !hasConfiguredReminders && verifiedPrescription == null && !isPendingVerification && !hasDecisionGuidance;

    // The header's right side (RemindersTab.tsx:195-209).
    final Widget? headerAction;
    if (showEmptyState) {
      headerAction = null;
    } else if (isPendingVerification && verifiedPrescription == null) {
      headerAction = MedTag(
        key: const Key('medicines-header-pending'),
        icon: LucideIcons.hourglass,
        label: texts.verificationPending,
        color: VdaColors.amber300,
      );
    } else {
      headerAction = MedButton(
        key: const Key('medicines-header-action'),
        icon: verifiedPrescription != null ? LucideIcons.bell : LucideIcons.upload,
        label: verifiedPrescription != null ? texts.configureReminders : texts.uploadRx,
        expand: false,
        onTap: verifiedPrescription != null ? widget.onOpenReminders : widget.onSendPrescription,
      );
    }

    // The main part (RemindersTab.tsx:335-476).
    final Widget? main;
    if (!hasConfiguredReminders && verifiedPrescription != null) {
      main = VerifiedNoRemindersCard(
        texts: texts,
        prescription: verifiedPrescription,
        onConfigure: widget.onOpenReminders,
      );
    } else if (!hasConfiguredReminders && isPendingVerification && pendingSubmission != null) {
      main = null;
    } else if (!hasConfiguredReminders && isPendingVerification) {
      main = PendingVerificationCard(texts: texts);
    } else if (hasDecisionGuidance) {
      main = null;
    } else if (!hasConfiguredReminders) {
      main = MedicinesEmptyState(texts: texts, onUpload: widget.onSendPrescription);
    } else {
      main = null;
    }
    // KNOWN ISSUE #52 (copied): the list (and "clear all") is hidden while a rejection card shows, even when
    // reminders of the running plan exist (RemindersTab.tsx:370).
    final showList = hasConfiguredReminders && !hasDecisionGuidance;

    final syncError = reminders.contextSyncError;
    final children = <Widget>[
      if (syncError != null) SyncErrorNote(text: syncError),
      if (hasDecisionGuidance && draft != null)
        DecisionGuidanceCard(
          texts: texts,
          verificationStatus: verificationStatus!,
          reason: draft.patientReviewReason,
          onResubmit: widget.onSendPrescription,
        ),
      if (pendingSubmission != null) PendingExtractionCard(texts: texts, submission: pendingSubmission),
      if (hasConfiguredReminders)
        TodayCard(
          texts: texts,
          progress: snapshot.progress,
          nextDose: nextDoseOf(snapshot, indiaClockTime(widget._now())),
        ),
      if (snapshot.notificationPermission != 'granted')
        NotificationCallout(texts: texts, permission: snapshot.notificationPermission, onEnable: _enableNotifications),
      ?main,
      if (showList) ...[
        // NEW DESIGN: says who checked the medicines below (Gaps 4 row 25), with the PWA's own words.
        Row(
          children: [
            const Icon(LucideIcons.shieldCheck, size: 20, color: VdaColors.emerald400),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texts.verifiedPrescription,
                style: MedStyles.secondary.copyWith(fontWeight: FontWeight.w700, color: VdaColors.emerald200),
              ),
            ),
          ],
        ),
        for (final reminder in snapshot.reminders)
          ReminderMedicineCard(
            texts: texts,
            reminder: reminder,
            outcomes: snapshot.todayOutcomeByKey,
            busyKey: _busy,
            onRecord: (time, action) => _record(snapshot, reminder.id, time, action),
            onSnooze: (time) => _snooze(reminder.id, time),
            onDelete: () => _delete(reminder.id),
          ),
        Center(
          child: _ClearAllButton(label: texts.clearAll, onTap: () => _clearAll(texts)),
        ),
      ],
    ];

    return ColoredBox(
      color: VdaColors.slate950,
      child: Column(
        children: [
          _Header(title: texts.title, action: headerAction),
          Expanded(
            child: SingleChildScrollView(
              key: const Key('medicines-list'),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final headerAction = action;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Semantics(
            header: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.pill, size: 24, color: VdaColors.emerald400),
                const SizedBox(width: 8),
                Flexible(child: Text(title, style: MedStyles.header)),
              ],
            ),
          ),
          ?headerAction,
        ],
      ),
    );
  }
}

class _ClearAllButton extends StatelessWidget {
  const _ClearAllButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('medicines-clear-all'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.bellOff, size: 18, color: VdaColors.slate400),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label, style: const TextStyle(fontSize: 16, height: 1.3, color: VdaColors.slate400)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
