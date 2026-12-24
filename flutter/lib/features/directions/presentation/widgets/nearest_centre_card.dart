import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/location_card.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';

/// "सबसे पास, डॉक्टर वाला केंद्र: पीएचसी मोहना, 1.3 किमी [कॉल करें] [रास्ता देखें]".
///
/// Shown where the app already sends the patient to a centre: under a Sehat Saathi reply, and in the emergency
/// card. Before the village is known, why not, with the button that fixes it ([LocationCard]). "Show way" opens Google Maps (21 Dec 2026: the app gives no
/// directions of its own). If the centre cannot be found within [wait] it shows nothing, so the reply or the
/// emergency card around it is never blocked and never stuck on "loading".
class NearestCentreCard extends ConsumerStatefulWidget {
  const NearestCentreCard({super.key, required this.need});

  final DirectionsNeed need;

  /// How long the card waits for the nearest centre before it gives up quietly.
  static const wait = Duration(seconds: 15);

  @override
  ConsumerState<NearestCentreCard> createState() => _NearestCentreCardState();
}

class _NearestCentreCardState extends ConsumerState<NearestCentreCard> {
  Future<DirectionsAnswer>? _answer;
  String? _askedFor;

  /// Asks once per village: a failure is shown as nothing, and is not asked again on every rebuild.
  Future<DirectionsAnswer>? _answerFor(DirectionsVillage? village) {
    if (village == null) return null;
    if (_askedFor != village.code) {
      _askedFor = village.code;
      _answer = ref
          .read(directionsControllerProvider.notifier)
          .answer(need: widget.need)
          .timeout(NearestCentreCard.wait);
    }
    return _answer;
  }

  @override
  Widget build(BuildContext context) {
    final hi = ref.watch(languageProvider) == 'hi';
    final text = DirectionsTexts.of(hi ? 'hi' : 'en');
    final directions = ref.watch(directionsControllerProvider);
    final future = _answerFor(directions.village);
    if (future == null) return LocationCard(status: directions.location, hi: hi);
    return FutureBuilder<DirectionsAnswer>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _Frame(
            key: Key('nearest-loading-${widget.need.name}'),
            child: Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: VdaColors.emerald300),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(text.loading, style: const TextStyle(fontSize: 14, color: VdaColors.slate300)),
                ),
              ],
            ),
          );
        }
        final centre = snapshot.data?.centre;
        if (snapshot.hasError || centre == null) return const SizedBox.shrink();
        return NearestCentreHero(
          key: Key('nearest-${widget.need.name}'),
          centre: centre,
          hi: hi,
          title: text.nearestTitles[widget.need],
        );
      },
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.35)),
      ),
      child: child,
    );
  }
}
