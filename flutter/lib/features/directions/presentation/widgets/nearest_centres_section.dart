import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';

/// "आपके सबसे पास": the three nearest government centres with a doctor, from our own list. The district list from
/// the backend has only some of them (the first 20, A to Z), and often not the nearest.
///
/// Under "Your own health centres" (Dr. Garima's list, [exclude]) it is only rows, "Also near you": one big card at
/// the top, not two.
class NearestCentresSection extends ConsumerWidget {
  const NearestCentresSection({
    super.key,
    required this.centres,
    required this.text,
    required this.hi,
    this.exclude = const {},
  });

  /// Every centre near the village, nearest first.
  final List<CentreTrip> centres;
  final DirectionsTexts text;
  final bool hi;

  /// The village's own sub-centre and PHC, shown above: not again here.
  final Set<String> exclude;

  /// Levels with a doctor. Sub-centres are left out until the clinical lead says which needs they serve.
  static const doctorLevels = {'PHC', 'CHC', 'SDH', 'DH'};

  static List<CentreTrip> pick(List<CentreTrip> centres, {Set<String> exclude = const {}}) => centres
      .where(
        (centre) =>
            centre.government && doctorLevels.contains(centre.level) && centre.routed && !exclude.contains(centre.id),
      )
      .take(3)
      .toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearest = pick(centres, exclude: exclude);
    if (nearest.isEmpty) return const SizedBox.shrink();
    if (exclude.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(icon: LucideIcons.mapPinned, label: hi ? 'पास के और केंद्र' : 'Also near you'),
          const SizedBox(height: 2),
          for (final centre in nearest) CentreListRow(centre: centre, hi: hi),
        ],
      );
    }
    // The nearest one large, with "Call" and "Show way" (Google Maps); the next two as short rows.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NearestCentreHero(centre: nearest.first, hi: hi, title: text.nearestToYou),
        for (final centre in nearest.skip(1)) CentreListRow(centre: centre, hi: hi),
      ],
    );
  }
}

/// A heading over a list: a small picture and bold words.
class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: VdaColors.emerald300),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
          ),
        ),
      ],
    );
  }
}
