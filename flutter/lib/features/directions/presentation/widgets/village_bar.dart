import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/location_card.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/nearest_centres_section.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_sheet.dart';

/// The top of the hospital list: where the distances are from ("हरफला से दूरी (आप यहाँ हैं)"), found from the phone's
/// location, or why it is not known with the button that fixes it; then the nearest centres; and the switch that
/// shows private hospitals too, when the list has any. No village question (21 Dec 2026).
class HospitalsVillageBar extends ConsumerWidget {
  const HospitalsVillageBar({super.key, required this.privateCount, this.searching = false, this.afterVillage});

  /// Private hospitals in the list (shown or not). The switch is shown only when there are some.
  final int privateCount;

  /// The patient is searching by name: the nearest centres are not shown, only the matching list.
  final bool searching;

  /// "Find a service" (17 Dec meeting): under the nearest centres, or alone while a service is chosen.
  final Widget? afterVillage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hi = ref.watch(languageProvider) == 'hi';
    final text = DirectionsTexts.of(hi ? 'hi' : 'en');
    final directions = ref.watch(directionsControllerProvider);
    final controller = ref.read(directionsControllerProvider.notifier);
    final village = directions.village;
    final home = village != null && !searching ? directions.home : const <CentreTrip>[];
    final homeIds = {for (final centre in home) centre.id};
    final nearest =
        village != null && !searching && NearestCentresSection.pick(directions.nearby, exclude: homeIds).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (village == null)
          LocationCard(status: directions.location, hi: hi)
        else
          Row(
            children: [
              const Icon(LucideIcons.mapPin, size: 16, color: VdaColors.emerald400),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text.distanceFromHere(village.label(hi: hi)),
                  key: const Key('village-bar-from'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: VdaColors.slate100),
                ),
              ),
              const SizedBox(width: 8),
              if (directions.nearbyStatus == NearbyStatus.loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: VdaColors.emerald400),
                )
              else if (directions.nearbyStatus == NearbyStatus.error)
                _Link(
                  key: const Key('village-bar-retry'),
                  label: text.retry,
                  onTap: () => unawaited(controller.loadNearby()),
                ),
            ],
          ),
        // The answer first (21 Dec review): the nearest centre with a doctor, then "need a test or treatment?", then
        // the other hospitals. While a service is chosen ([searching]), only its centres ([afterVillage]).
        // The village's own sub-centre and PHC first, when Dr. Garima's list names the village (23 Dec 2026).
        if (village != null && home.isNotEmpty) ...[
          const SizedBox(height: 16),
          HomeCentresCard(
            centres: home,
            village: village.label(hi: hi),
            hi: hi,
          ),
        ],
        if (nearest) ...[
          SizedBox(height: home.isEmpty ? 16 : 20),
          NearestCentresSection(centres: directions.nearby, text: text, hi: hi, exclude: homeIds),
        ],
        if (afterVillage case final after? when village != null) ...[const SizedBox(height: 22), after],
        if (nearest) ...[
          const SizedBox(height: 22),
          // The nearest ones are not repeated in the list below, so it holds "the other hospitals".
          SectionTitle(icon: LucideIcons.building2, label: text.otherHospitals),
        ],
        // Not a switch: a plain button that says what it does, then how to go back.
        if (privateCount > 0) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _PrivateButton(
              key: const Key('show-private'),
              shown: directions.includePrivate,
              label: directions.includePrivate ? text.showGovernmentOnly : '${text.showPrivate} ($privateCount)',
              onTap: () => controller.setIncludePrivate(!directions.includePrivate),
            ),
          ),
        ],
      ],
    );
  }
}

/// "निजी अस्पताल भी दिखाएँ (4)" or, once they are shown, "सिर्फ़ सरकारी अस्पताल दिखाएँ".
class _PrivateButton extends StatelessWidget {
  const _PrivateButton({super.key, required this.shown, required this.label, required this.onTap});

  final bool shown;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: VdaColors.slate800,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: VdaColors.slate700),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  shown ? LucideIcons.shieldCheck : LucideIcons.building,
                  size: 16,
                  color: shown ? VdaColors.emerald400 : VdaColors.slate300,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: VdaColors.slate100),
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

class _Link extends StatelessWidget {
  const _Link({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: VdaColors.emerald300),
          ),
        ),
      ),
    );
  }
}
