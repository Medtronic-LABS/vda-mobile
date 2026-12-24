import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// The full-screen SOS emergency dial, copied from the PWA (VdaTab.tsx:1093-1171).
/// Four call cards open the phone dialer. Subtitles are English-only, as in the PWA.
class SosDialSheet extends StatelessWidget {
  const SosDialSheet({super.key, required this.lang, required this.onClose});

  final String lang;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final hi = lang == 'hi';
    // Titles from the PWA dictionary (utils/i18n.ts:177-181, 380-384).
    final cards = [
      _DialCard(
        number: '108',
        title: hi ? '108 एम्बुलेंस' : '108 Ambulance',
        subtitle: 'National Ambulance Service',
        background: VdaColors.red950.withValues(alpha: 0.6),
        border: VdaColors.red500.withValues(alpha: 0.4),
        subtitleColor: VdaColors.red300,
        iconColor: VdaColors.red400,
      ),
      _DialCard(
        number: '104',
        title: hi ? '104 स्वास्थ्य सलाह' : '104 Health Advice',
        subtitle: 'State Medical Advice & Tele-Triage',
        background: VdaColors.emerald950.withValues(alpha: 0.6),
        border: VdaColors.emerald500.withValues(alpha: 0.4),
        subtitleColor: VdaColors.emerald300,
        iconColor: VdaColors.emerald400,
      ),
      _DialCard(
        number: '112',
        title: hi ? '112 राष्ट्रीय आपातकाल' : '112 National SOS',
        subtitle: 'All-in-One Emergency SOS',
        background: VdaColors.slate900,
        border: VdaColors.slate800,
        subtitleColor: VdaColors.slate400,
        iconColor: VdaColors.slate300,
      ),
      _DialCard(
        number: '14555',
        title: hi ? '14555 आयुष्मान' : '14555 Ayushman',
        subtitle: 'PM-JAY Health Coverage Helpline',
        background: VdaColors.amber950.withValues(alpha: 0.5),
        border: VdaColors.amber500.withValues(alpha: 0.4),
        subtitleColor: VdaColors.amber300,
        iconColor: VdaColors.amber400,
      ),
    ];

    return Container(
      color: VdaColors.slate950.withValues(alpha: 0.95),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: VdaColors.slate800)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.phone, size: 16, color: VdaColors.red400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hi ? 'आपातकालीन त्वरित डायल (24x7)' : 'Emergency Quick Dial (24x7)',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      hi ? 'बंद करें' : 'Close',
                      style: const TextStyle(fontSize: 12, color: VdaColors.slate300),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.separated(
              itemCount: cards.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, index) => cards[index],
            ),
          ),
          GestureDetector(
            key: const Key('sos-done'),
            onTap: onClose,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(16)),
              alignment: Alignment.center,
              child: Text(
                hi ? 'संपन्न' : 'Done',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One call card: tapping opens the phone dialer with [number].
class _DialCard extends StatelessWidget {
  const _DialCard({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.background,
    required this.border,
    required this.subtitleColor,
    required this.iconColor,
  });

  final String number;
  final String title;
  final String subtitle;
  final Color background;
  final Color border;
  final Color subtitleColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('dial-$number'),
        onTap: () => launchUrl(Uri(scheme: 'tel', path: number)),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: subtitleColor)),
                  ],
                ),
              ),
              Icon(LucideIcons.phone, size: 20, color: iconColor),
            ],
          ),
        ),
      ),
    );
  }
}
