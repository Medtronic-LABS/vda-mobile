import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';

/// What a card's "सुनें" is called while it reads: "place-" and the centre's id.
String placeSpeechId(String id) => 'place-$id';

/// A round button with one picture and its word under it ("कॉल करें", "सुनें", "रास्ता"), so it is known without
/// guessing the picture (21 Dec review: unlabelled buttons). [label] is also what a screen reader says.
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = VdaColors.emerald400,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  /// Lit up while it works (reading aloud).
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 60,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: active ? color : VdaColors.slate800,
                  shape: BoxShape.circle,
                  border: Border.all(color: active ? color : VdaColors.slate700),
                ),
                child: Icon(icon, size: 18, color: active ? VdaColors.slate950 : color),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "सुनें" on a card: reads [speech] aloud; tapped again while it reads, stops. Says so when the voice cannot play.
class ListenButton extends ConsumerWidget {
  const ListenButton({super.key, required this.id, required this.speech, required this.text});

  /// From [placeSpeechId].
  final String id;
  final String speech;
  final DirectionsTexts text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speaking = ref.watch(voiceControllerProvider.select((voice) => voice.speakingMessageId)) == id;
    return RoundAction(
      icon: speaking ? LucideIcons.volumeX : LucideIcons.volume2,
      label: speaking ? text.stop : text.listen,
      active: speaking,
      onTap: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final played = await ref.read(voiceControllerProvider.notifier).readText(id, speech);
        if (!played) messenger?.showSnackBar(SnackBar(content: Text(text.speechFailed)));
      },
    );
  }
}
