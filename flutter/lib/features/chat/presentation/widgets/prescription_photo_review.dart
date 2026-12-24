import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/spinning_loader.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// The review screen over the chat after a prescription photo is taken, copied from the PWA (VdaTab.tsx:924-936).
/// Nothing is sent until "पुष्टि करें और अपलोड करें".
class PrescriptionPhotoReview extends StatelessWidget {
  const PrescriptionPhotoReview({
    super.key,
    required this.photo,
    required this.lang,
    required this.uploading,
    required this.chatBusy,
    required this.onRetake,
    required this.onCancel,
    required this.onConfirm,
  });

  final PrescriptionFile photo;
  final String lang;

  /// Disables every button and shows "पर्ची अपलोड हो रही है…".
  final bool uploading;

  /// An answer is being prepared: Confirm waits, as in the PWA (`isProcessing`).
  final bool chatBusy;

  final VoidCallback onRetake;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final hi = lang == 'hi';
    final title = hi ? 'पर्ची की फोटो देखें' : 'Review prescription photo';
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Container(
        key: const Key('photo-review'),
        color: VdaColors.slate950.withValues(alpha: 0.95),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, height: 28 / 18, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 16),
            Text(
              hi
                  ? 'लिखावट साफ़ और पूरी दिख रही है? पुष्टि करने पर ही फोटो भेजी जाएगी।'
                  : 'Is the whole prescription clear and readable? The photo is sent only after you confirm.',
              style: const TextStyle(fontSize: 14, height: 20 / 14, color: VdaColors.slate300),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(
                  color: VdaColors.slate900,
                  child: Image.memory(
                    photo.bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: hi ? 'खींची हुई पर्ची' : 'Captured prescription',
                  ),
                ),
              ),
            ),
            if (uploading) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    const SpinningLoader(color: VdaColors.emerald200),
                    const SizedBox(width: 8),
                    Text(
                      hi ? 'पर्ची अपलोड हो रही है…' : 'Uploading prescription…',
                      style: const TextStyle(fontSize: 14, height: 20 / 14, color: VdaColors.emerald200),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ReviewButton(
                    key: const Key('photo-retake'),
                    label: hi ? 'फिर फोटो लें' : 'Retake',
                    minHeight: 48,
                    border: VdaColors.emerald500,
                    foreground: VdaColors.emerald100,
                    enabled: !uploading,
                    onTap: onRetake,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ReviewButton(
                    key: const Key('photo-cancel'),
                    label: hi ? 'रद्द करें' : 'Cancel',
                    minHeight: 48,
                    border: VdaColors.slate600,
                    foreground: VdaColors.slate200,
                    enabled: !uploading,
                    onTap: onCancel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _ReviewButton(
              key: const Key('photo-confirm'),
              label: hi ? 'पुष्टि करें और अपलोड करें' : 'Confirm & Upload',
              minHeight: 56,
              background: VdaColors.emerald500,
              foreground: VdaColors.slate950,
              enabled: !uploading && !chatBusy,
              onTap: onConfirm,
            ),
          ],
        ),
      ),
    );
  }
}

/// A review button: outlined (Retake, Cancel) or filled green (Confirm & Upload); half-faded when disabled.
class _ReviewButton extends StatelessWidget {
  const _ReviewButton({
    super.key,
    required this.label,
    required this.minHeight,
    required this.foreground,
    required this.enabled,
    required this.onTap,
    this.background,
    this.border,
  });

  final String label;
  final double minHeight;
  final Color foreground;
  final bool enabled;
  final VoidCallback onTap;
  final Color? background;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
              border: border == null ? null : Border.all(color: border!),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
