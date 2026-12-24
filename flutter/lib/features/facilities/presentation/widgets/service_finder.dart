import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_sheet.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_map.dart';

/// "Find a service": the patient picks what they need (an eye doctor, a pregnancy check-up, an ultrasound), and sees
/// the government centres that offer it and WHEN: the nearest one first with its days and times, "Open now" or "Opens
/// Tuesday 2 PM", "Call" and "Show way"; the nearest one open today when that one is not; then a map and the others,
/// numbered as on the map. Not in the PWA. The same answer comes under a chat reply when the patient asks for a
/// service in their own words (ServiceAnswerCard).
///
/// From the 17 Dec 2026 meeting with the client: the point is to help the patient choose WHICH centre to go to for
/// a service; the route itself is left to Google Maps ("we are not trying to replace Google Maps"), and the
/// directions are not read aloud. Which centre offers what, and when, is Dr. Garima's list for the pilot area (23 Dec
/// 2026), from the server; only its services are tiles, and only those a centre near the village offers. A centre
/// she does not list offers nothing here: the app does not guess.
///
/// Privacy: the map shows our own list. Google is never asked to search for places or routes from the app; the
/// route opens in the patient's own Google Maps app, with only the centre's location or name.
class ServiceFinder extends StatelessWidget {
  const ServiceFinder({
    super.key,
    required this.catalogue,
    required this.selected,
    required this.onSelect,
    required this.centres,
    required this.start,
    required this.hi,
    required this.onOpen,
    required this.mapBuilder,
    this.now = DateTime.now,
  });

  /// How many centres the map and the list show at most ("the 5, 10 places around").
  static const shown = 10;

  final ServiceCatalogue catalogue;

  /// The chosen service's id, or null: the service tiles only.
  final String? selected;
  final void Function(String? serviceId) onSelect;

  /// Every centre near the village, nearest first.
  final List<CentreTrip> centres;

  /// The village's point: where the map starts and the "you" dot.
  final GeoPoint? start;
  final bool hi;

  final void Function(Uri uri) onOpen;
  final ServiceMapBuilder mapBuilder;

  /// The phone's clock ([clockProvider]), for "open today elsewhere".
  final DateTime Function() now;

  /// The centres that offer [serviceId], nearest first, at most [limit].
  static List<CentreTrip> offering(List<CentreTrip> centres, String serviceId, {int limit = shown}) =>
      centres.where((centre) => centre.offers(serviceId)).take(limit).toList();

  /// The nearer government centre the patient would go to by habit, which does not offer [serviceId]: said, so they
  /// do not walk there first (Mohna, X-ray: PHC Mohna at 1.3 km has none; CHC Kurali at 14 km is shown). The nearest
  /// one with a doctor if any is nearer, as people know it; else the nearest. Null when the nearest offers it.
  static CentreTrip? passedOver(List<CentreTrip> centres, String serviceId) {
    final first = centres.indexWhere((centre) => centre.offers(serviceId));
    if (first <= 0) return null;
    final nearer = [
      for (final centre in centres.take(first))
        if (centre.government && centre.services.isNotEmpty) centre,
    ];
    if (nearer.isEmpty) return null;
    return nearer.where((centre) => centre.offers('doctor')).firstOrNull ?? nearer.first;
  }

  /// The services some centre near the village offers, in the list's order: the only tiles worth showing.
  static List<CareService> available(ServiceCatalogue catalogue, List<CentreTrip> centres) => [
    for (final service in catalogue.services)
      if (centres.any((centre) => centre.offers(service.id))) service,
  ];

  @override
  Widget build(BuildContext context) {
    final text = ServiceFinderTexts(hi: hi);
    final options = available(catalogue, centres);
    if (options.isEmpty) return const SizedBox.shrink(key: Key('service-finder'));
    final service = catalogue.byId(selected);
    if (service == null) {
      return Column(
        key: const Key('service-finder'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            text.question,
            style: const TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(text.questionSub, style: const TextStyle(fontSize: 13, height: 1.35, color: VdaColors.slate400)),
          const SizedBox(height: 12),
          ServiceGrid(services: options, hi: hi, onSelect: onSelect),
        ],
      );
    }
    final found = offering(centres, service.id);
    final now = this.now();
    final skipped = found.isEmpty ? null : passedOver(centres, service.id);
    // The answer first (21 Dec review: the nearest centre was at the bottom of the screen): the service chips, the
    // nearest centre with "Call" and "Show way", the map, the others, and "call before you go" last.
    return Column(
      key: const Key('service-finder'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServiceChips(services: options, selected: service.id, hi: hi, onSelect: onSelect),
        const SizedBox(height: 12),
        if (found.isEmpty)
          Text(
            text.noneNear,
            key: const Key('service-count'),
            style: const TextStyle(fontSize: 15, height: 1.4, color: VdaColors.slate300),
          )
        else ...[
          NearestCentreHero(
            centre: found.first,
            hi: hi,
            title: text.nearestFor(service.label(hi: hi)),
            serviceId: service.id,
          ),
          if (SoonerLine.pick(found, service.id, now) case (final centre, final offer)) ...[
            const SizedBox(height: 10),
            SoonerLine(centre: centre, offer: offer, hi: hi),
          ],
          if (skipped != null) ...[
            const SizedBox(height: 10),
            PassedOverLine(
              text: text.passedOver(skipped.label(hi: hi), skipped.distance(hi: hi)),
            ),
          ],
          const SizedBox(height: 14),
          ServiceMapFrame(
            height: 220,
            child: mapBuilder(centres: found, start: start, hi: hi, youLabel: text.yourVillage, approximateLabel: ''),
          ),
          if (found.length > 1) ...[
            const SizedBox(height: 10),
            Text(
              text.others(found.length - 1),
              key: const Key('service-count'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            for (final (index, centre) in found.indexed.skip(1))
              CentreListRow(centre: centre, hi: hi, number: index + 1, serviceId: service.id),
          ],
        ],
        const SizedBox(height: 12),
        CallFirstLine(
          hi: hi,
          note: catalogue.note(hi: hi),
        ),
      ],
    );
  }
}

/// The services in one row that scrolls sideways, "All hospitals" first: the chosen one lit up and scrolled into
/// view, any other one tap away. One row instead of "Change" and the twelve tiles again (21 Dec review).
class ServiceChips extends StatefulWidget {
  const ServiceChips({
    super.key,
    required this.services,
    required this.selected,
    required this.hi,
    required this.onSelect,
  });

  final List<CareService> services;
  final String selected;
  final bool hi;

  /// Null: "All hospitals", back to the whole list.
  final void Function(String? serviceId) onSelect;

  @override
  State<ServiceChips> createState() => _ServiceChipsState();
}

class _ServiceChipsState extends State<ServiceChips> {
  final _chosen = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showChosen(Duration.zero);
  }

  @override
  void didUpdateWidget(ServiceChips old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _showChosen(const Duration(milliseconds: 250));
  }

  void _showChosen(Duration duration) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _chosen.currentContext;
      if (context != null && context.mounted) {
        Scrollable.ensureVisible(context, alignment: 0.35, duration: duration, curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = ServiceFinderTexts(hi: widget.hi);
    return SingleChildScrollView(
      key: const Key('service-chips'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _ServiceChip(
            key: const Key('service-clear'),
            icon: LucideIcons.building2,
            label: text.allHospitals,
            chosen: false,
            onTap: () => widget.onSelect(null),
          ),
          for (final option in widget.services) ...[
            const SizedBox(width: 8),
            KeyedSubtree(
              key: option.id == widget.selected ? _chosen : null,
              child: _ServiceChip(
                key: Key('service-chip-${option.id}'),
                icon: serviceIcon(option.id),
                colour: serviceColour(option.id),
                label: option.label(hi: widget.hi),
                chosen: option.id == widget.selected,
                onTap: () => widget.onSelect(option.id),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One service in the row: its picture and name, lit up when chosen.
class _ServiceChip extends StatelessWidget {
  const _ServiceChip({
    super.key,
    required this.icon,
    required this.label,
    required this.chosen,
    required this.onTap,
    this.colour = VdaColors.emerald400,
  });

  final IconData icon;
  final String label;
  final bool chosen;
  final VoidCallback onTap;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final colour = this.colour;
    return Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? colour : VdaColors.slate900,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: chosen ? colour : VdaColors.slate700),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: chosen ? VdaColors.slate950 : colour),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: chosen ? VdaColors.slate950 : VdaColors.slate100,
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

/// The services as tiles, three to a row: a picture and the plain name, large enough to tap. The ones most asked for
/// first (the list's "top": a doctor, BP and sugar, a pregnancy check-up, tests ...), and "More" for the rest.
class ServiceGrid extends StatefulWidget {
  const ServiceGrid({super.key, required this.services, required this.hi, required this.onSelect});

  final List<CareService> services;
  final bool hi;
  final void Function(String serviceId) onSelect;

  @override
  State<ServiceGrid> createState() => _ServiceGridState();
}

class _ServiceGridState extends State<ServiceGrid> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    const gap = 10.0;
    final text = ServiceFinderTexts(hi: widget.hi);
    final top = [
      for (final service in widget.services)
        if (service.top) service,
    ];
    final rest = [
      for (final service in widget.services)
        if (!service.top) service,
    ];
    final shown = top.isEmpty || _all ? widget.services : top;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 2 * gap) / 3;
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final option in shown)
                SizedBox(
                  width: width,
                  child: _ServiceTile(
                    key: Key('service-${option.id}'),
                    icon: serviceIcon(option.id),
                    colour: serviceColour(option.id),
                    label: option.label(hi: widget.hi),
                    onTap: () => widget.onSelect(option.id),
                  ),
                ),
              if (top.isNotEmpty && rest.isNotEmpty)
                SizedBox(
                  width: width,
                  child: _ServiceTile(
                    key: const Key('service-more'),
                    icon: _all ? LucideIcons.chevronUp : LucideIcons.layoutGrid,
                    label: _all ? text.fewer : text.more(rest.length),
                    quiet: true,
                    onTap: () => setState(() => _all = !_all),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The map's rounded frame, with a thin border, as the cards have.
class ServiceMapFrame extends StatelessWidget {
  const ServiceMapFrame({super.key, required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('service-map'),
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VdaColors.slate700),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(17), child: child),
    );
  }
}

/// One colour per family of services, so the tiles are told apart at a glance and the same service has the same
/// colour on its tile, its chip and the centre's page: green for the doctor and BP, pink for a mother's care, amber
/// for children, teal for tests, sky blue for the eyes, ears, teeth and skin, violet for scans, orange for bones and
/// surgery, red for blood.
Color serviceColour(String serviceId) => switch (serviceId) {
  'pregnancy' || 'women' || 'delivery' || 'csection' => VdaColors.pink400,
  'child' || 'nutrition' => VdaColors.amber400,
  'tests' => VdaColors.teal400,
  'eye' || 'ent' || 'teeth' || 'skin' => VdaColors.sky400,
  'ultrasound' || 'xray' || 'mri' => VdaColors.violet400,
  'bones' || 'physio' || 'surgery' => VdaColors.orange400,
  'blood_bank' => VdaColors.red400,
  _ => VdaColors.emerald400,
};

/// One picture per service, so the tiles can be found without reading.
IconData serviceIcon(String serviceId) => switch (serviceId) {
  'doctor' => LucideIcons.stethoscope,
  'bp_sugar' => LucideIcons.heartPulse,
  'pregnancy' => LucideIcons.calendarHeart,
  'tests' => LucideIcons.testTube,
  'women' => LucideIcons.venus,
  'child' => LucideIcons.baby,
  'eye' => LucideIcons.eye,
  'ultrasound' => LucideIcons.scanLine,
  'xray' => LucideIcons.scan,
  'mri' => LucideIcons.scanSearch,
  'ecg' => LucideIcons.activity,
  'teeth' => LucideIcons.smile,
  'skin' => LucideIcons.hand,
  'ent' => LucideIcons.ear,
  'bones' => LucideIcons.bone,
  'mental' => LucideIcons.brain,
  'surgery' => LucideIcons.scissors,
  'physio' => LucideIcons.accessibility,
  'nutrition' => LucideIcons.apple,
  'delivery' => LucideIcons.bedDouble,
  'csection' => LucideIcons.hospital,
  'blood_bank' => LucideIcons.droplet,
  _ => LucideIcons.plus,
};

/// The way to Google Maps for a centre: by its point when we know the building (an OpenStreetMap or gate point),
/// else by its name and district, which Google finds better than our estimate (18 Dec test: "CHC Kurali, Faridabad,
/// Haryana" found CHC Kaurali, 15 km from Mohna). Only the centre goes to Google; the patient's own Google Maps app
/// adds where they are, and asks them first.
Uri googleMapsLink(CentreTrip centre, {required String area}) {
  final point = centre.point;
  final destination = point != null && !centre.pointApproximate
      ? '${point.lat.toStringAsFixed(6)},${point.lon.toStringAsFixed(6)}'
      : [centre.name, if (area.isNotEmpty) area].join(', ');
  return Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': destination});
}

/// The way to Google Maps for a hospital of the district list that is not near the village (no point of ours): by
/// its name and town, as Google finds it ("B K Hospital, Faridabad, Haryana").
Uri facilityMapsLink(Facility facility) {
  final parts = <String>[];
  for (final part in [facility.name, facility.city, facility.district, facility.state]) {
    final value = part?.trim() ?? '';
    if (value.isNotEmpty && !parts.contains(value)) parts.add(value);
  }
  return Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': parts.join(', ')});
}

/// The centre's number, as on its map pin.
class NumberDot extends StatelessWidget {
  const NumberDot({super.key, required this.number, required this.colour, this.size = 20});

  final int number;
  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
      child: Text(
        '$number',
        style: TextStyle(fontSize: size * 0.58, fontWeight: FontWeight.w800, color: VdaColors.slate950, height: 1),
      ),
    );
  }
}

/// The texts of "find a service".
class ServiceFinderTexts {
  const ServiceFinderTexts({required this.hi});

  final bool hi;

  String get question => hi ? 'कोई जाँच या इलाज चाहिए?' : 'Need a test or treatment?';
  String get questionSub =>
      hi ? 'चुनें, और देखें कि पास में यह कहाँ और कब मिलेगा।' : 'Pick one to see where near you, and when.';

  /// The tile that shows the rest: "और 12", "12 more".
  String more(int count) => hi ? 'और $count सेवाएँ' : '$count more';
  String get fewer => hi ? 'कम दिखाएँ' : 'Show fewer';
  String get yourVillage => hi ? 'आपका गाँव' : 'Your village';
  String get allHospitals => hi ? 'सभी अस्पताल' : 'All hospitals';
  String get noneNear => hi ? 'पास में कोई सरकारी केंद्र नहीं मिला' : 'No government centre found near you';

  /// "सभी 8 केंद्र नक्शे पर देखें"
  String seeAll(int count) => hi ? 'सभी $count केंद्र नक्शे पर देखें' : 'See all $count on the map';

  /// "मोहना PHC (1.3 किमी) में यह सेवा नहीं है।" In Hindi "this service", not its name, which reads oddly after "में"
  /// (18 Dec rehearsal). English says the same, short.
  String passedOver(String name, String distance) =>
      hi ? '$name ($distance) में यह सेवा नहीं है।' : '$name ($distance) does not have this service.';

  /// Over the nearest centre: "सबसे पास: एक्स-रे".
  String nearestFor(String service) => hi ? 'सबसे पास: $service' : 'Nearest for $service';

  /// Over the rest of the list.
  String others(int count) => hi ? 'पास के और $count केंद्र' : '$count more centre${count == 1 ? '' : 's'} near you';
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.colour = VdaColors.emerald400,
    this.quiet = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// The service's family colour ([serviceColour]).
  final Color colour;

  /// "More": grey, so it does not look like a service.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final colour = quiet ? VdaColors.slate300 : this.colour;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: quiet ? VdaColors.slate900 : VdaColors.slate800,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: colour.withValues(alpha: 0.18),
          child: Ink(
            height: 108,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              // A soft wash of the service's colour from the top, so each family reads as one.
              gradient: quiet
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [colour.withValues(alpha: 0.13), VdaColors.slate800.withValues(alpha: 0)],
                    ),
              border: Border.all(color: quiet ? VdaColors.slate700 : colour.withValues(alpha: 0.28)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colour.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(color: colour.withValues(alpha: 0.35)),
                  ),
                  child: Icon(icon, size: 22, color: colour),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: VdaColors.slate100,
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

/// "The nearer one does not offer it": so the patient does not walk there first.
class PassedOverLine extends StatelessWidget {
  const PassedOverLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('service-passed-over'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.circleSlash, size: 16, color: VdaColors.amber300),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4, color: VdaColors.slate100)),
        ),
      ],
    );
  }
}
