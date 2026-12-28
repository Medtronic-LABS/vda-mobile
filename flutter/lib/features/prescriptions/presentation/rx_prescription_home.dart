import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/sos_dial_sheet.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_photo_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';
import 'package:sehat_saathi/features/prescriptions/presentation/rx_texts.dart';
import 'package:sehat_saathi/features/reminders/presentation/widgets/medicines_ui.dart';

/// Opens the prescription photo screen over the app (from the chat or the Medicines tab, once approved).
Future<void> openRxPhotoScreen(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      backgroundColor: VdaColors.slate950,
      body: SafeArea(child: RxPrescriptionHome(onClose: () => Navigator.of(context).pop())),
    ),
  ),
);

/// The prescription photo screen (replaces the backend's upload page and the chat's old photo upload).
///
/// While no prescription is approved it is the app's first screen, with [locked] set: a message says what opens
/// after the CHO's check. Then the newest photo's state, the photo step (take, check, send) and the recent photos.
/// The 108 emergency dial is always one tap away.
class RxPrescriptionHome extends ConsumerStatefulWidget {
  const RxPrescriptionHome({super.key, this.locked = false, this.onClose});

  final bool locked;

  /// Shows a back button (the screen was opened over the app).
  final VoidCallback? onClose;

  @override
  ConsumerState<RxPrescriptionHome> createState() => _RxPrescriptionHomeState();
}

class _RxPrescriptionHomeState extends ConsumerState<RxPrescriptionHome> {
  bool _showSos = false;

  @override
  void initState() {
    super.initState();
    // Opened over the app: check the status once. As the first screen, the shell keeps it fresh.
    if (widget.onClose != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(ref.read(rxStatusControllerProvider.notifier).refresh());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    final texts = rxTextsFor(lang);
    final status = ref.watch(rxStatusControllerProvider);
    final photo = ref.watch(rxPhotoControllerProvider);
    final photos = ref.read(rxPhotoControllerProvider.notifier);
    final latest = status.latest;

    final page = Stack(
      children: [
        ListView(
          key: const Key('rx-home'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _Header(texts: texts, onClose: widget.onClose, onEmergency: () => setState(() => _showSos = true)),
            const SizedBox(height: 16),
            if (widget.locked) ...[_LockedCard(texts: texts), const SizedBox(height: 16)],
            // Shown once there is something to say, so the minute checks do not make it blink.
            if (latest != null || status.failure != null) ...[
              _StatusCard(
                texts: texts,
                latest: latest,
                loading: status.loading,
                failed: status.failure != null,
                onCheck: () => unawaited(ref.read(rxStatusControllerProvider.notifier).refresh()),
              ),
              const SizedBox(height: 16),
            ],
            _PhotoCard(
              texts: texts,
              state: photo,
              clearerAsked: latest?.state == RxPhotoState.sendClearer,
              onTake: () => unawaited(photos.takePhoto()),
              onSend: () => unawaited(photos.send()),
            ),
            if (status.photos.length > 1) ...[
              const SizedBox(height: 20),
              _RecentPhotos(texts: texts, photos: status.photos),
            ],
          ],
        ),
        if (_showSos)
          Positioned.fill(
            child: SosDialSheet(lang: lang, onClose: () => setState(() => _showSos = false)),
          ),
      ],
    );
    if (widget.onClose == null) return page;
    // Opened over the app: leaving it drops the message or photo shown, so the next visit starts clean.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) photos.reset();
      },
      child: page,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.texts, required this.onClose, required this.onEmergency});

  final RxTexts texts;
  final VoidCallback? onClose;
  final VoidCallback onEmergency;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onClose case final close?) ...[
          Semantics(
            button: true,
            label: texts.back,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('rx-back'),
              behavior: HitTestBehavior.opaque,
              onTap: close,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(LucideIcons.arrowLeft, size: 24, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
        Expanded(child: Text(texts.title, style: MedStyles.header)),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: texts.emergency,
          excludeSemantics: true,
          child: GestureDetector(
            key: const Key('rx-emergency'),
            behavior: HitTestBehavior.opaque,
            onTap: onEmergency,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: VdaColors.red500.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: VdaColors.red400.withValues(alpha: 0.5)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.phone, size: 18, color: VdaColors.red300),
                  SizedBox(width: 6),
                  Text(
                    '108',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: VdaColors.red300),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.texts});

  final RxTexts texts;

  @override
  Widget build(BuildContext context) {
    return MedCard(
      key: const Key('rx-locked'),
      borderColor: VdaColors.amber400.withValues(alpha: 0.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.lock, size: 24, color: VdaColors.amber300),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(texts.lockedTitle, style: MedStyles.cardTitle),
                const SizedBox(height: 6),
                Text(lockChatUntilApproved ? texts.lockedBodyWithChat : texts.lockedBody, style: MedStyles.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The colour and icon of a photo state, so the state never depends on colour alone.
(IconData, Color) _stateLook(RxPhotoState state) => switch (state) {
  RxPhotoState.received => (LucideIcons.hourglass, VdaColors.amber300),
  RxPhotoState.checked => (LucideIcons.shieldCheck, VdaColors.emerald400),
  RxPhotoState.sendClearer => (LucideIcons.camera, VdaColors.amber300),
  RxPhotoState.talkToAnm => (LucideIcons.phone, VdaColors.red300),
};

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.texts,
    required this.latest,
    required this.loading,
    required this.failed,
    required this.onCheck,
  });

  final RxTexts texts;
  final RxRecentPhoto? latest;
  final bool loading;
  final bool failed;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final photo = latest;
    return MedCard(
      key: const Key('rx-status'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photo != null) ...[
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_stateLook(photo.state).$1, size: 24, color: _stateLook(photo.state).$2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          texts.stateTitle(photo.state),
                          style: MedStyles.cardTitle.copyWith(color: _stateLook(photo.state).$2),
                        ),
                        const SizedBox(height: 4),
                        Text(texts.stateBody(photo.state), style: MedStyles.body),
                        if (photo.note case final note?) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${texts.anmNote}: $note',
                            key: const Key('rx-anm-note'),
                            style: MedStyles.body.copyWith(color: Colors.white),
                          ),
                        ],
                        if (photo.uploadedAt case final at?) ...[
                          const SizedBox(height: 4),
                          Text(rxIndiaDateTime(at), style: MedStyles.secondary),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (failed && !loading) ...[
            Text(texts.statusFailed, key: const Key('rx-status-failed'), style: MedStyles.secondary),
            const SizedBox(height: 12),
          ],
          MedButton(
            key: const Key('rx-check-again'),
            icon: LucideIcons.refreshCw,
            label: loading ? texts.checking : texts.checkAgain,
            kind: MedButtonKind.outline,
            onTap: loading ? null : onCheck,
          ),
        ],
      ),
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.texts,
    required this.state,
    required this.clearerAsked,
    required this.onTake,
    required this.onSend,
  });

  final RxTexts texts;
  final RxCaptureState state;
  final bool clearerAsked;
  final VoidCallback onTake;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final photo = state.photo;
    final sending = state.step == RxPhotoStep.sending;
    final opening = state.step == RxPhotoStep.opening;
    final message = _message();

    return MedCard(
      key: const Key('rx-photo'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null) ...[message, const SizedBox(height: 14)],
          if (photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: VdaColors.slate800,
                constraints: const BoxConstraints(maxHeight: 360),
                child: Image.memory(
                  photo.bytes,
                  key: const Key('rx-preview'),
                  fit: BoxFit.contain,
                  semanticLabel: texts.photoAlt,
                  gaplessPlayback: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(texts.previewQuestion, style: MedStyles.body),
            const SizedBox(height: 12),
            MedButton(
              key: const Key('rx-send'),
              icon: sending ? LucideIcons.loaderCircle : LucideIcons.send,
              label: sending ? texts.sending : texts.send,
              onTap: sending ? null : onSend,
            ),
            const SizedBox(height: 10),
            MedButton(
              key: const Key('rx-take-again'),
              icon: LucideIcons.camera,
              label: texts.takeAgain,
              kind: MedButtonKind.outline,
              onTap: sending ? null : onTake,
            ),
          ] else ...[
            _Tip(icon: LucideIcons.scanLine, text: texts.tipWhole),
            const SizedBox(height: 8),
            _Tip(icon: LucideIcons.fileText, text: texts.tipFlat),
            const SizedBox(height: 14),
            MedButton(
              key: const Key('rx-take-photo'),
              icon: LucideIcons.camera,
              label: opening
                  ? texts.opening
                  : (clearerAsked || state.step == RxPhotoStep.retake ? texts.takeClearerPhoto : texts.takePhoto),
              onTap: opening ? null : onTake,
            ),
          ],
        ],
      ),
    );
  }

  /// The line above the photo step: sent, retake (with each problem), or what went wrong.
  Widget? _message() {
    final failure = state.failure;
    return switch (state.step) {
      RxPhotoStep.sent => _Message(
        key: const Key('rx-sent'),
        icon: LucideIcons.circleCheck,
        color: VdaColors.emerald400,
        lines: [texts.sent],
      ),
      RxPhotoStep.retake => _Message(
        key: const Key('rx-retake'),
        icon: LucideIcons.triangleAlert,
        color: VdaColors.amber300,
        lines: [texts.retake, for (final problem in state.problems) texts.problem(problem)],
      ),
      _ when failure != null => _Message(
        key: const Key('rx-failure'),
        icon: LucideIcons.circleAlert,
        color: VdaColors.red300,
        lines: [texts.failure(failure)],
      ),
      _ => null,
    };
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.icon, required this.color, required this.lines});

  final IconData icon;
  final Color color;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, line) in lines.indexed) ...[
                    if (index > 0) const SizedBox(height: 6),
                    Text(
                      line,
                      style: index == 0 ? MedStyles.body.copyWith(fontWeight: FontWeight.w700) : MedStyles.body,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: VdaColors.slate300),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: MedStyles.secondary)),
      ],
    );
  }
}

class _RecentPhotos extends StatelessWidget {
  const _RecentPhotos({required this.texts, required this.photos});

  final RxTexts texts;
  final List<RxRecentPhoto> photos;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('rx-recent'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(texts.yourPhotos, style: MedStyles.cardTitle),
        const SizedBox(height: 8),
        for (final photo in photos)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(_stateLook(photo.state).$1, size: 20, color: _stateLook(photo.state).$2),
                const SizedBox(width: 10),
                Expanded(child: Text(texts.stateTitle(photo.state), style: MedStyles.body)),
                if (photo.uploadedAt case final at?) Text(rxIndiaDateTime(at), style: MedStyles.secondary),
              ],
            ),
          ),
      ],
    );
  }
}

/// The Medicines tab while no prescription is approved: medicines and reminders show after the CHO's check, and a
/// button leads to the prescription screen.
class RxLockedTab extends ConsumerWidget {
  const RxLockedTab({super.key, required this.onOpenPrescription});

  final VoidCallback onOpenPrescription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final texts = rxTextsFor(ref.watch(languageProvider));
    return ListView(
      key: const Key('rx-medicines-locked'),
      padding: const EdgeInsets.all(16),
      children: [
        MedCard(
          borderColor: VdaColors.amber400.withValues(alpha: 0.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.lock, size: 24, color: VdaColors.amber300),
                  const SizedBox(width: 12),
                  Expanded(child: Text(texts.medicinesLockedTitle, style: MedStyles.cardTitle)),
                ],
              ),
              const SizedBox(height: 8),
              Text(texts.medicinesLockedBody, style: MedStyles.body),
              const SizedBox(height: 16),
              MedButton(
                key: const Key('rx-go-to-prescription'),
                icon: LucideIcons.camera,
                label: texts.goToPrescription,
                onTap: onOpenPrescription,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
