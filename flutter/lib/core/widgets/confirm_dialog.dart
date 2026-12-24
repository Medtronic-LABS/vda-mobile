import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// The app's stand-in for the browser's `window.confirm` (used by the PWA's Profile and Medicines tabs).
///
/// Same message and the same two buttons, Cancel and OK. KNOWN ISSUE #38 (copied): the PWA's confirm texts are
/// English only, so callers pass the PWA's English text. The in-app dialog itself is an expected difference
/// (parity/expected_differences.md). Returns true only when OK is tapped.
Future<bool> showConfirmDialog(BuildContext context, String message) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: VdaColors.slate900,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: VdaColors.slate800),
      ),
      content: Text(
        message,
        style: const TextStyle(fontSize: 14, height: 20 / 14, color: VdaColors.slate100),
      ),
      actions: [
        TextButton(
          key: const Key('confirm-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel', style: TextStyle(color: VdaColors.slate300)),
        ),
        TextButton(
          key: const Key('confirm-ok'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text(
            'OK',
            style: TextStyle(fontWeight: FontWeight.w700, color: VdaColors.emerald400),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
