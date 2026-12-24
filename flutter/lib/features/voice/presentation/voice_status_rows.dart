import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/spinning_loader.dart';
import 'package:sehat_saathi/core/widgets/tailwind_animations.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';

/// The voice rows in the chat list, under the offline banner and above "preparing your answer"
/// (VdaTab.tsx:870-911): listening, sending the recording, the words heard, sending the question, a voice
/// problem, and "preparing the spoken answer".
List<Widget> voiceStatusRows(VoiceState voice, String lang, {required VoidCallback onCancelRecording}) {
  final hi = lang == 'hi';
  return [
    if (voice.phase == VoicePhase.recording)
      TailwindPulse(
        key: const Key('voice-recording'),
        child: _Row(
          color: VdaColors.emerald950.withValues(alpha: 0.8),
          border: VdaColors.emerald500.withValues(alpha: 0.5),
          children: [
            const TailwindPing(child: _Dot()),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hi ? 'सुन रहे हैं... कृपया बोलिए' : 'Listening... Please speak',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VdaColors.emerald200),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hi
                        ? 'बोलना समाप्त होने पर माइक्रोफोन दबाएं।'
                        : 'Tap the microphone again when you finish speaking.',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              key: const Key('voice-cancel'),
              onTap: onCancelRecording,
              child: Text(
                hi ? 'रद्द करें' : 'Cancel',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: VdaColors.emerald100,
                  decoration: TextDecoration.underline,
                  decorationColor: VdaColors.emerald100,
                ),
              ),
            ),
          ],
        ),
      ),
    if (voice.phase == VoicePhase.transcribing)
      _WaitingRow(
        key: const Key('voice-transcribing'),
        text: hi ? 'आवाज़ भेजी और समझी जा रही है…' : 'Sending and transcribing your voice…',
      ),
    if ((voice.phase == VoicePhase.autoSending || voice.phase == VoicePhase.waitingForVda) &&
        voice.transcript.isNotEmpty)
      _Row(
        key: const Key('voice-transcript'),
        color: VdaColors.slate900,
        border: VdaColors.emerald500.withValues(alpha: 0.3),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hi ? 'आपका प्रश्न भेजा जा रहा है:' : 'Sending your voice question:',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VdaColors.emerald100),
                ),
                const SizedBox(height: 4),
                Text(voice.transcript, style: const TextStyle(fontSize: 12, color: VdaColors.slate300)),
              ],
            ),
          ),
        ],
      ),
    if (voice.phase == VoicePhase.autoSending)
      _WaitingRow(
        key: const Key('voice-auto-sending'),
        text: hi ? 'प्रश्न VDA को भेजा जा रहा है…' : 'Sending your question to VDA…',
      ),
    if (voice.phase == VoicePhase.error && voice.error.isNotEmpty)
      Semantics(
        liveRegion: true,
        child: _Row(
          key: const Key('voice-error'),
          color: VdaColors.red950.withValues(alpha: 0.6),
          border: VdaColors.red500.withValues(alpha: 0.4),
          children: [
            Expanded(
              child: Text(voice.error, style: const TextStyle(fontSize: 12, color: VdaColors.red100)),
            ),
          ],
        ),
      ),
    if (voice.preparing)
      _WaitingRow(
        key: const Key('voice-preparing'),
        text: hi ? 'आवाज़ में जवाब तैयार हो रहा है…' : 'Preparing spoken answer…',
      ),
  ];
}

/// `p-3 rounded-2xl border text-xs flex items-center gap-2`.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.color, required this.border, required this.children});

  final Color color;
  final Color border;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(children: children),
  );
}

/// A spinner and one line of text.
class _WaitingRow extends StatelessWidget {
  const _WaitingRow({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: _Row(
      color: VdaColors.slate900,
      border: VdaColors.emerald500.withValues(alpha: 0.4),
      children: [
        const SpinningLoader(color: VdaColors.emerald400),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VdaColors.emerald100),
          ),
        ),
      ],
    ),
  );
}

/// The 12 px green dot of the listening row.
class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: const BoxDecoration(color: VdaColors.emerald400, shape: BoxShape.circle),
  );
}
