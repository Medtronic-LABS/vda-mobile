import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/location_card.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_sheet.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_finder.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_map.dart';

/// Under a chat reply, when the patient asked where to get a service in their own words ("एक्स-रे कहाँ होगा?",
/// "aankh ka doctor kahan milega"): the government centres near their village that offer it, with when (Dr. Garima's
/// list), on a small map and as the three nearest, the nearest first with "call" and "show way" (Google Maps), and
/// "see all on the map", which opens the Hospitals tab on the same service. One answer in both places, as the 17 Dec
/// meeting asked ("one app, one experience"; Dr. Garima: "if they ask where that service is, we show them the
/// facility"). Not in the PWA.
class ServiceAnswerCard extends ConsumerWidget {
  const ServiceAnswerCard({super.key, required this.serviceId});

  final String serviceId;

  /// The nearest ones shown in the chat; the rest are one tap away.
  static const shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hi = ref.watch(languageProvider) == 'hi';
    final text = ServiceFinderTexts(hi: hi);
    final directions = ref.watch(directionsControllerProvider);
    if (directions.village == null) return LocationCard(status: directions.location, hi: hi);
    final service = directions.catalogue.byId(serviceId);
    if (directions.nearbyStatus != NearbyStatus.ready || service == null) return const SizedBox.shrink();
    final all = ServiceFinder.offering(directions.nearby, serviceId);
    final found = all.take(shown).toList();
    final skipped = found.isEmpty ? null : ServiceFinder.passedOver(directions.nearby, serviceId);
    final sooner = SoonerLine.pick(all, serviceId, ref.watch(clockProvider)());
    // The same order as the Hospitals tab (21 Dec review): the nearest centre with "Call" and "Show way" first, then
    // the map and the next ones, and "call before you go".
    return Container(
      key: Key('service-answer-$serviceId'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (found.isEmpty)
            Text(text.noneNear, style: const TextStyle(fontSize: 15, height: 1.4, color: VdaColors.slate300))
          else ...[
            NearestCentreHero(
              centre: found.first,
              hi: hi,
              title: text.nearestFor(service.label(hi: hi)),
              serviceId: serviceId,
            ),
            if (sooner case (final centre, final offer)) ...[
              const SizedBox(height: 10),
              SoonerLine(centre: centre, offer: offer, hi: hi),
            ],
            if (skipped != null) ...[
              const SizedBox(height: 10),
              PassedOverLine(
                text: text.passedOver(skipped.label(hi: hi), skipped.distance(hi: hi)),
              ),
            ],
            const SizedBox(height: 12),
            ServiceMapFrame(
              height: 170,
              child: ref.watch(serviceMapBuilderProvider)(
                centres: found,
                start: directions.villagePoint,
                hi: hi,
                youLabel: text.yourVillage,
                approximateLabel: '',
              ),
            ),
            for (final (index, centre) in found.indexed.skip(1))
              CentreListRow(centre: centre, hi: hi, number: index + 1, serviceId: serviceId),
            const SizedBox(height: 10),
            _SeeAll(
              label: text.seeAll(all.length),
              onTap: () {
                ref.read(selectedServiceProvider.notifier).select(serviceId);
                ref.read(openHospitalsProvider.notifier).open();
              },
            ),
          ],
          const SizedBox(height: 10),
          CallFirstLine(
            hi: hi,
            note: directions.catalogue.note(hi: hi),
          ),
        ],
      ),
    );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VdaColors.emerald500.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('service-answer-see-all'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.map, size: 18, color: VdaColors.emerald300),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: VdaColors.emerald300),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
