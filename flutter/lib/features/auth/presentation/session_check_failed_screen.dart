import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// Shown when the saved login could not be checked (offline, timeout or server error).
/// The saved login is kept, and the patient can try again. Hindi only, as in the PWA (App.tsx:1314-1335).
class SessionCheckFailedScreen extends StatelessWidget {
  const SessionCheckFailedScreen({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VdaColors.slate950,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384), // max-w-sm
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.sparkles, size: 32, color: VdaColors.emerald400),
                const SizedBox(height: 16),
                const Text(
                  'अभी आपका सुरक्षित लॉग इन जाँच नहीं पा रहे हैं',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    height: 28 / 18,
                    fontWeight: FontWeight.w700,
                    color: VdaColors.slate100,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'इंटरनेट चालू करें और फिर कोशिश करें। आपकी सहेजी हुई जानकारी सुरक्षित है।',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 20 / 14, color: VdaColors.slate300),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: onRetry,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(color: VdaColors.emerald500, borderRadius: BorderRadius.circular(12)),
                    child: const Text(
                      'फिर कोशिश करें',
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.5,
                        fontWeight: FontWeight.w700,
                        color: VdaColors.slate950,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
