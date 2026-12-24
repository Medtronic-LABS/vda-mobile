import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';

/// What the patient sees and hears while the village the phone is in is not known: why, and the one thing that fixes
/// it. Not in the PWA. Since 21 Dec 2026 the app asks for no village (Harish: get the location when the app opens,
/// "like all other apps").
class LocationTexts {
  const LocationTexts({required this.hi});

  final bool hi;

  String get finding => hi ? 'आपकी जगह देख रहे हैं…' : 'Finding where you are…';

  String title(LocationStatus status) => switch (status) {
    LocationStatus.notAllowed || LocationStatus.blocked =>
      hi ? 'पास का अस्पताल देखने के लिए लोकेशन की अनुमति दें' : 'Allow location to see the hospital nearest to you',
    LocationStatus.off => hi ? 'फ़ोन की लोकेशन बंद है' : 'Your phone\'s location is off',
    LocationStatus.rough =>
      hi ? 'सही गाँव के लिए "सटीक लोकेशन" चालू करें' : 'Turn on "precise location" to find your village',
    LocationStatus.outside => hi ? 'आपका गाँव नहीं मिला' : 'Your village was not found',
    LocationStatus.failed => hi ? 'आपकी जगह नहीं मिल पाई' : 'Could not find where you are',
    LocationStatus.finding || LocationStatus.found => finding,
  };

  String detail(LocationStatus status) => switch (status) {
    LocationStatus.notAllowed =>
      hi ? 'लोकेशन सिर्फ़ आपका गाँव जानने के लिए ली जाती है।' : 'It is used only to find your village.',
    LocationStatus.blocked =>
      hi
          ? 'सेटिंग में "अनुमतियाँ" खोलें और "लोकेशन" चालू करें।'
          : 'In Settings, open "Permissions" and turn on "Location".',
    LocationStatus.off =>
      hi ? 'पास का अस्पताल देखने के लिए लोकेशन चालू करें।' : 'Turn it on to see the hospital nearest to you.',
    LocationStatus.rough =>
      hi ? 'अभी फ़ोन सिर्फ़ अंदाज़न जगह दे रहा है।' : 'The phone is giving only an approximate location.',
    LocationStatus.outside =>
      hi
          ? 'अभी दूरी सिर्फ़ फ़रीदाबाद ज़िले के गाँवों के लिए दिखती है।'
          : 'Distances are shown only for villages in Faridabad district for now.',
    LocationStatus.failed =>
      hi ? 'इंटरनेट देखें, या खुली जगह में फिर कोशिश करें।' : 'Check the internet, or try again in the open.',
    LocationStatus.finding || LocationStatus.found => '',
  };

  /// The button, or null when there is nothing to tap.
  String? button(LocationStatus status) => switch (status) {
    LocationStatus.notAllowed => hi ? 'लोकेशन की अनुमति दें' : 'Allow location',
    LocationStatus.off => hi ? 'लोकेशन चालू करें' : 'Turn on location',
    LocationStatus.blocked || LocationStatus.rough => hi ? 'सेटिंग खोलें' : 'Open settings',
    LocationStatus.outside || LocationStatus.failed => hi ? 'फिर कोशिश करें' : 'Try again',
    LocationStatus.finding || LocationStatus.found => null,
  };

  /// What the voice says in place of the nearest centre.
  String spoken(LocationStatus status) {
    final button = this.button(status);
    if (button == null) return finding;
    return hi ? '${title(status)}। नीचे "$button" बटन दबाएँ।' : '${title(status)}. Tap "$button" below.';
  }
}

/// The card in place of the nearest centre: "Finding where you are…", or why the village is not known and one big
/// button that fixes it ("Allow location", "Turn on location", "Open settings", "Try again").
class LocationCard extends ConsumerWidget {
  const LocationCard({super.key, required this.status, required this.hi});

  final LocationStatus status;
  final bool hi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = LocationTexts(hi: hi);
    if (status == LocationStatus.finding || status == LocationStatus.found) {
      return Container(
        key: const Key('location-finding'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: VdaColors.slate900,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VdaColors.slate800),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: VdaColors.emerald300),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text.finding, style: const TextStyle(fontSize: 14, color: VdaColors.slate300)),
            ),
          ],
        ),
      );
    }
    final button = text.button(status);
    final detail = text.detail(status);
    return Container(
      key: Key('location-${status.name}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VdaColors.emerald900.withValues(alpha: 0.7), VdaColors.slate900],
        ),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: VdaColors.emerald500.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: Icon(_icon(status), size: 22, color: VdaColors.emerald300),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text.title(status),
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(detail, style: const TextStyle(fontSize: 13, height: 1.4, color: VdaColors.slate300)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (button != null) ...[
            const SizedBox(height: 12),
            Semantics(
              button: true,
              child: Material(
                color: VdaColors.emerald500,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const Key('location-fix'),
                  onTap: () => unawaited(ref.read(directionsControllerProvider.notifier).fixLocation()),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_buttonIcon(status), size: 18, color: VdaColors.slate950),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            button,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: VdaColors.slate950,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _icon(LocationStatus status) => switch (status) {
    LocationStatus.off => LucideIcons.mapPinOff,
    LocationStatus.outside => LucideIcons.mapPinned,
    LocationStatus.failed => LucideIcons.wifiOff,
    _ => LucideIcons.mapPin,
  };

  static IconData _buttonIcon(LocationStatus status) => switch (status) {
    LocationStatus.blocked || LocationStatus.rough => LucideIcons.settings,
    LocationStatus.outside || LocationStatus.failed => LucideIcons.refreshCw,
    _ => LucideIcons.locateFixed,
  };
}
