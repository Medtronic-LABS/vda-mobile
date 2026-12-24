import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/network/network_status.dart';

/// The amber connection message at the bottom of the chat (PWA VdaTab.tsx:863-869).
/// Hidden while online; "restored" shows for 6 seconds after the connection returns.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.state, required this.lang});

  final NetworkState state;
  final String lang;

  @override
  Widget build(BuildContext context) {
    if (state == NetworkState.online) return const SizedBox.shrink();
    final hi = lang == 'hi';
    final text = state == NetworkState.offline
        ? (hi
              ? 'इंटरनेट कनेक्शन नहीं है। कनेक्शन आने पर अपना प्रश्न फिर भेजें।'
              : 'You are offline. Send your question again when connected.')
        : (hi
              ? 'कनेक्शन वापस आ गया है। ज़रूरत हो तो अपना प्रश्न फिर भेजें।'
              : 'Connection restored. Retry your question if needed.');
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: VdaColors.amber950.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VdaColors.amber500.withValues(alpha: 0.4)),
        ),
        child: Text(text, style: const TextStyle(fontSize: 12, color: VdaColors.amber100)),
      ),
    );
  }
}
