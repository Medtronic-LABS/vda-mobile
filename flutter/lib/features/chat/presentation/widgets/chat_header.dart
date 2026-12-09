import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// The chat's top bar (PWA VdaTab.tsx:587-627): logo, patient name, read-aloud switch and SOS button.
/// The PWA's developer-only "Safety Trigger" test button is deliberately not copied (parity checklist 2.2).
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.patientName,
    required this.lang,
    required this.autoVoiceEnabled,
    required this.onToggleAutoVoice,
    required this.onOpenSos,
  });

  final String patientName;
  final String lang;
  final bool autoVoiceEnabled;
  final VoidCallback onToggleAutoVoice;
  final VoidCallback onOpenSos;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 640; // Tailwind `sm:` breakpoint
    final autoVoiceLabel = lang == 'hi' ? 'जवाब अपने-आप सुनाएँ' : 'Read answers aloud automatically';
    return Container(
      padding: wide
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [VdaColors.emerald600, VdaColors.teal500],
              ),
              boxShadow: const [
                BoxShadow(color: VdaColors.emerald950, blurRadius: 6, spreadRadius: -1, offset: Offset(0, 4)),
              ],
            ),
            child: const Icon(LucideIcons.sparkles, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              patientName,
              style: const TextStyle(
                fontSize: 14,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: -0.35,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: autoVoiceLabel,
            button: true,
            toggled: autoVoiceEnabled,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('auto-voice-toggle'),
              onTap: onToggleAutoVoice,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VdaColors.slate700),
                ),
                child: Icon(
                  autoVoiceEnabled ? LucideIcons.volume2 : LucideIcons.volumeX,
                  size: 16,
                  color: VdaColors.slate200,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Semantics(
            label: 'Emergency Speed Dial (24x7)',
            button: true,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('sos-button'),
              onTap: onOpenSos,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: VdaColors.emerald500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.phone, size: 14, color: VdaColors.emerald400),
                    SizedBox(width: 4),
                    Text(
                      'SOS',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: VdaColors.emerald400),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
