import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/service_hours.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_finder.dart';

/// A centre's own page, and the parts that show when a service runs: from Dr. Garima's list for the pilot area
/// (23 Dec 2026: Ballabgarh SDH, PHCs Chhainsa and Dayalpur and their sub-centres). Not in the PWA.
///
/// The days and times are the usual week as her list gives them; whether a service is open now is worked out on the
/// phone. Nothing is said for a time her list does not give: "call to ask the time".

/// Green when open, amber when it opens later today, blue for another day.
Color openColour(OpenStatus status) => switch (status.kind) {
  OpenKind.openNow || OpenKind.allDay => VdaColors.emerald400,
  OpenKind.laterToday => VdaColors.amber300,
  OpenKind.tomorrow || OpenKind.later => VdaColors.sky400,
  OpenKind.unknown => VdaColors.slate400,
};

/// "● Open now · till 1 PM", "● Opens Tuesday 2 PM": nothing when not known.
class OpenPill extends StatelessWidget {
  const OpenPill({super.key, required this.status, required this.hi});

  final OpenStatus status;
  final bool hi;

  @override
  Widget build(BuildContext context) {
    final label = HoursTexts(hi: hi).status(status);
    if (label == null) return const SizedBox.shrink();
    final colour = openColour(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colour.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w800, color: colour),
            ),
          ),
        ],
      ),
    );
  }
}

/// A service's days and times at a centre, and whether it is open now: "🕑 Mon–Sat 9 AM–1 PM  ● Open now".
class ServiceTimeLine extends ConsumerWidget {
  const ServiceTimeLine({super.key, required this.offer, required this.hi, this.size = 13.5});

  final ServiceOffer offer;
  final bool hi;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = openStatus(offer.times, ref.watch(clockProvider)());
    final when = offer.when(hi: hi);
    return Wrap(
      spacing: 8,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              when.isEmpty ? LucideIcons.phoneCall : LucideIcons.clock3,
              size: size + 1,
              color: when.isEmpty ? VdaColors.amber300 : VdaColors.slate300,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                when.isEmpty ? HoursTexts(hi: hi).askTime : when,
                style: TextStyle(
                  fontSize: size,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: when.isEmpty ? VdaColors.amber100 : VdaColors.slate100,
                ),
              ),
            ),
          ],
        ),
        OpenPill(status: status, hi: hi),
      ],
    );
  }
}

/// "Services and times ›": opens the centre's page.
class CentreDetailsLink extends StatelessWidget {
  const CentreDetailsLink({super.key, required this.hi, required this.onTap});

  final bool hi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.listChecks, size: 15, color: VdaColors.emerald300),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  CentreSheetTexts(hi: hi).allServices,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: VdaColors.emerald300),
                ),
              ),
              const Icon(LucideIcons.chevronRight, size: 16, color: VdaColors.emerald300),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens [centre]'s page from the bottom of the screen.
Future<void> showCentreSheet(BuildContext context, CentreTrip centre) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: VdaColors.slate900,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.88,
    minChildSize: 0.5,
    maxChildSize: 0.95,
    builder: (context, scroll) => CentreSheet(centre: centre, scroll: scroll),
  ),
);

/// A centre's page: what it offers and when, grouped as a patient looks for it (doctors and clinics; tests and scans;
/// delivery and hospital care), the tests done there, other facts (ambulance), the villages a sub-centre serves, and
/// "call before you go".
class CentreSheet extends ConsumerWidget {
  const CentreSheet({super.key, required this.centre, this.scroll});

  final CentreTrip centre;
  final ScrollController? scroll;

  static const _tests = {'tests', 'ultrasound', 'xray', 'mri', 'ecg'};
  static const _hospital = {'delivery', 'csection', 'blood_bank'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hi = ref.watch(languageProvider) == 'hi';
    final text = CentreSheetTexts(hi: hi);
    final directions = ref.watch(directionsControllerProvider);
    final now = ref.watch(clockProvider)();
    final kind = CareKind.of(level: centre.level, government: centre.government, name: centre.name);
    final phone = centre.phone;
    final parent = directions.centreById(centre.under);
    final clinics = [
      for (final offer in centre.offerings)
        if (!_tests.contains(offer.service) && !_hospital.contains(offer.service)) offer,
    ];
    final scans = [
      for (final offer in centre.offerings)
        if (_tests.contains(offer.service)) offer,
    ];
    final care = [
      for (final offer in centre.offerings)
        if (_hospital.contains(offer.service)) offer,
    ];
    final note = directions.catalogue.note(hi: hi);
    return ListView(
      key: Key('centre-sheet-${centre.id}'),
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: VdaColors.slate600, borderRadius: BorderRadius.circular(4)),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KindTile(kind: kind, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    centre.label(hi: hi),
                    style: const TextStyle(fontSize: 21, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: centre.distance(hi: hi),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        TextSpan(text: '  ·  ${kind.label(hi: hi)}'),
                      ],
                    ),
                    style: const TextStyle(fontSize: 14.5, height: 1.3, color: VdaColors.slate300),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('centre-sheet-close'),
              tooltip: text.close,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(LucideIcons.x, color: VdaColors.slate300),
            ),
          ],
        ),
        if (parent != null) ...[
          const SizedBox(height: 10),
          _ParentLine(
            label: text.under(parent.label(hi: hi)),
            onTap: () {
              Navigator.of(context).pop();
              showCentreSheet(context, parent);
            },
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            if (phone != null && phone.isNotEmpty) ...[
              Expanded(
                child: WideButton(
                  key: Key('sheet-call-${centre.id}'),
                  icon: LucideIcons.phone,
                  label: CentreTexts(hi: hi).call,
                  filled: false,
                  onTap: () => callNumber(ref, phone),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: WideButton(
                key: Key('sheet-way-${centre.id}'),
                icon: LucideIcons.navigation,
                label: CentreTexts(hi: hi).showWay,
                filled: true,
                onTap: () => openWay(ref, centre),
              ),
            ),
          ],
        ),
        if (_NowBox.summary(centre, now) != null) ...[
          const SizedBox(height: 16),
          _NowBox(centre: centre, now: now, hi: hi),
        ],
        if (clinics.isNotEmpty)
          _OfferGroup(icon: LucideIcons.stethoscope, title: text.clinics, offers: clinics, hi: hi),
        if (scans.isNotEmpty) _OfferGroup(icon: LucideIcons.testTube, title: text.scans, offers: scans, hi: hi),
        if (care.isNotEmpty) _OfferGroup(icon: LucideIcons.bedDouble, title: text.care, offers: care, hi: hi),
        if (centre.tests.isNotEmpty) ...[
          _GroupTitle(icon: LucideIcons.flaskConical, title: text.testsHere),
          _Chips(items: [for (final test in centre.tests) test.text(hi: hi)]),
        ],
        if (centre.facts.isNotEmpty) ...[
          _GroupTitle(icon: LucideIcons.info, title: text.alsoHere),
          for (final fact in centre.facts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    fact.en.startsWith('Ambulance') ? LucideIcons.ambulance : LucideIcons.circleCheck,
                    size: 17,
                    color: VdaColors.emerald300,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      fact.text(hi: hi),
                      style: const TextStyle(fontSize: 14.5, height: 1.35, color: VdaColors.slate100),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (centre.villagesServed.isNotEmpty) ...[
          _GroupTitle(icon: LucideIcons.house, title: text.villages),
          _Chips(items: [for (final village in centre.villagesServed) village.text(hi: hi)]),
        ],
        if (!centre.listed) ...[
          const SizedBox(height: 16),
          Text(text.notListed, style: const TextStyle(fontSize: 14.5, height: 1.4, color: VdaColors.slate300)),
        ],
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: VdaColors.amber500.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VdaColors.amber500.withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.phoneCall, size: 16, color: VdaColors.amber300),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  note.isNotEmpty ? note : CentreTexts(hi: hi).callFirst,
                  style: const TextStyle(fontSize: 13.5, height: 1.4, color: VdaColors.amber100),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What runs here right now, or what opens next: the first thing a patient wants to know.
class _NowBox extends StatelessWidget {
  const _NowBox({required this.centre, required this.now, required this.hi});

  final CentreTrip centre;
  final DateTime now;
  final bool hi;

  /// The services open now, or else the one that opens soonest; null when no time is known.
  static ({List<ServiceOffer> offers, OpenStatus status})? summary(CentreTrip centre, DateTime now) {
    final timed = [
      for (final offer in centre.offerings)
        if (openStatus(offer.times, now) case final status when status.kind != OpenKind.unknown) (offer, status),
    ];
    if (timed.isEmpty) return null;
    final open = [
      for (final (offer, status) in timed)
        if (status.kind == OpenKind.openNow) offer,
    ];
    if (open.isNotEmpty) {
      final closes = timed.where((entry) => entry.$2.kind == OpenKind.openNow).first.$2;
      return (offers: open, status: closes);
    }
    int rank(OpenStatus status) {
      final ahead = switch (status.kind) {
        OpenKind.laterToday => 0,
        OpenKind.tomorrow => 1,
        _ => ((status.day ?? now.weekday) - now.weekday + 7) % 7 + (status.kind == OpenKind.later ? 0 : 7),
      };
      return ahead * 24 * 60 + (status.minute ?? 0);
    }

    final upcoming = [
      for (final entry in timed)
        if (entry.$2.kind != OpenKind.allDay) entry,
    ]..sort((a, b) => rank(a.$2).compareTo(rank(b.$2)));
    if (upcoming.isEmpty) return null;
    final first = rank(upcoming.first.$2);
    return (
      offers: [
        for (final (offer, status) in upcoming)
          if (rank(status) == first) offer,
      ],
      status: upcoming.first.$2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = summary(centre, now)!;
    final text = CentreSheetTexts(hi: hi);
    final colour = openColour(found.status);
    final names = found.offers.map((offer) => offer.label(hi: hi)).join(', ');
    return Container(
      key: const Key('centre-sheet-now'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colour.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            found.status.kind == OpenKind.openNow ? text.openNowHere : text.opensNext,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: colour),
          ),
          const SizedBox(height: 4),
          Text(
            names,
            style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 8),
          OpenPill(status: found.status, hi: hi),
        ],
      ),
    );
  }
}

class _ParentLine extends StatelessWidget {
  const _ParentLine({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VdaColors.slate800,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('centre-sheet-parent'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(LucideIcons.gitFork, size: 16, color: VdaColors.slate300),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: VdaColors.slate100),
                ),
              ),
              const Icon(LucideIcons.chevronRight, size: 16, color: VdaColors.slate400),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: VdaColors.emerald300),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of services, one row each: its picture, its name at this centre, and when.
class _OfferGroup extends StatelessWidget {
  const _OfferGroup({required this.icon, required this.title, required this.offers, required this.hi});

  final IconData icon;
  final String title;
  final List<ServiceOffer> offers;
  final bool hi;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(icon: icon, title: title),
        Container(
          decoration: BoxDecoration(
            color: VdaColors.slate950.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VdaColors.slate800),
          ),
          child: Column(
            children: [
              for (final (index, offer) in offers.indexed)
                Container(
                  key: Key('sheet-offer-${offer.service}'),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: BoxDecoration(
                    border: index == offers.length - 1
                        ? null
                        : const Border(bottom: BorderSide(color: VdaColors.slate800)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: serviceColour(offer.service).withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(serviceIcon(offer.service), size: 18, color: serviceColour(offer.service)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              offer.label(hi: hi),
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 5),
                            ServiceTimeLine(offer: offer, hi: hi, size: 13),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: VdaColors.slate800,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: VdaColors.slate700),
            ),
            child: Text(
              item,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VdaColors.slate100),
            ),
          ),
      ],
    );
  }
}

/// "Health centres for your village": the sub-centre that serves the village and the PHC it comes under, from Dr.
/// Garima's list (each sub-centre lists its villages), each with what it is mostly visited for and when. Where the
/// ASHA and the government send the patient first; not always the nearest. Not from the patient's own records.
class HomeCentresCard extends ConsumerWidget {
  const HomeCentresCard({super.key, required this.centres, required this.village, required this.hi});

  /// The sub-centre first, then its PHC.
  final List<CentreTrip> centres;
  final String village;
  final bool hi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (centres.isEmpty) return const SizedBox.shrink();
    final text = CentreSheetTexts(hi: hi);
    return Container(
      key: const Key('home-centres'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VdaColors.emerald950.withValues(alpha: 0.95), VdaColors.slate900],
        ),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.house, size: 16, color: VdaColors.emerald300),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  text.yourCentres,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: VdaColors.emerald300),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            text.yourCentresSub(village),
            style: const TextStyle(fontSize: 12.5, height: 1.35, color: VdaColors.slate400),
          ),
          for (final (index, centre) in centres.indexed)
            CentreListRow(
              centre: centre,
              hi: hi,
              tag: centre.level == 'SHC' || centre.level == 'SC' ? text.subCentreFor(village) : text.phcFor(village),
              divider: index < centres.length - 1,
            ),
        ],
      ),
    );
  }
}

/// When the nearest centre for a service is not open today, the nearest one that is: "Open today: SDH Ballabgarh".
class SoonerLine extends ConsumerWidget {
  const SoonerLine({super.key, required this.centre, required this.offer, required this.hi});

  final CentreTrip centre;
  final ServiceOffer offer;
  final bool hi;

  /// The first centre of [found] after the nearest one that is open today, when the nearest is not; else null.
  static (CentreTrip, ServiceOffer)? pick(List<CentreTrip> found, String serviceId, DateTime now) {
    if (found.length < 2) return null;
    final first = found.first.offerFor(serviceId);
    if (first == null || openStatus(first.times, now).today) return null;
    for (final centre in found.skip(1)) {
      final offer = centre.offerFor(serviceId);
      if (offer != null && openStatus(offer.times, now).today) return (centre, offer);
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = CentreSheetTexts(hi: hi);
    return Material(
      color: VdaColors.emerald500.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('sooner-${centre.id}'),
        onTap: () => showCentreSheet(context, centre),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(LucideIcons.calendarClock, size: 17, color: VdaColors.emerald300),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text.openTodayAt(centre.label(hi: hi), centre.distance(hi: hi)),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ServiceTimeLine(offer: offer, hi: hi, size: 13),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The words of a centre's page and of "your health centres".
class CentreSheetTexts {
  const CentreSheetTexts({required this.hi});

  final bool hi;

  String get allServices => hi ? 'सभी सेवाएँ और समय' : 'All services and times';
  String get close => hi ? 'बंद करें' : 'Close';
  String get clinics => hi ? 'डॉक्टर और क्लिनिक' : 'Doctors and clinics';
  String get scans => hi ? 'जाँच, एक्स-रे और स्कैन' : 'Tests, X-ray and scans';
  String get care => hi ? 'डिलीवरी और भर्ती' : 'Delivery and hospital care';
  String get testsHere => hi ? 'यहाँ होने वाली जाँचें' : 'Tests done here';
  String get alsoHere => hi ? 'और जानकारी' : 'Also here';
  String get villages => hi ? 'इन गाँवों के लिए' : 'Villages it serves';
  String get openNowHere => hi ? 'अभी यहाँ खुला है' : 'Open here now';
  String get opensNext => hi ? 'अगली बार खुलेगा' : 'Opens next';
  String get notListed => hi
      ? 'इस केंद्र की सेवाओं और समय की जानकारी अभी हमारे पास नहीं है।'
      : 'We do not have this centre’s services and times yet.';

  /// The village's own centres, from the health department's list (not the patient's records or prescription).
  String get yourCentres => hi ? 'आपके गाँव के स्वास्थ्य केंद्र' : 'Health centres for your village';
  String yourCentresSub(String village) => hi
      ? 'स्वास्थ्य विभाग की सूची के अनुसार $village इनके अंतर्गत आता है'
      : '$village comes under these, as per the health department’s list';
  String subCentreFor(String village) => hi ? '$village का उप-केंद्र' : 'Sub-centre for $village';
  String phcFor(String village) => hi ? '$village का PHC' : 'PHC for $village';

  /// "छांसा PHC के अंतर्गत" for a sub-centre.
  String under(String phc) => hi ? '$phc के अंतर्गत' : 'Comes under $phc';

  /// Over a centre open today when the nearest is not.
  String openTodayAt(String name, String distance) =>
      hi ? 'आज खुला मिलेगा: $name ($distance)' : 'Open today: $name ($distance)';
}
