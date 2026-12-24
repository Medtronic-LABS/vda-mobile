import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/spinning_loader.dart';

/// Shown at the bottom of the chat while an answer is being prepared (PWA VdaTab.tsx:913-921).
class ProcessingIndicator extends StatelessWidget {
  const ProcessingIndicator({super.key, required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context) {
    final hi = lang == 'hi';
    return Semantics(
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.85),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: VdaColors.slate900,
                border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.3)),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SpinningLoader(color: VdaColors.emerald400),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          hi ? 'सेहत साथी आपका प्रश्न समझ रही है…' : 'VDA is preparing your answer…',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: VdaColors.emerald100,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hi ? 'कृपया एक क्षण प्रतीक्षा करें' : 'Please wait a moment',
                          style: const TextStyle(fontSize: 10, color: VdaColors.slate400),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
