import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_rules.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/listen_button.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/nearest_centres_section.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/village_bar.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_rules.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_texts.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_finder.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_map.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a `tel:` number in the phone app, or a web page in the browser (the PWA's links). Tests replace it.
final directoryLinkOpenerProvider = Provider<void Function(Uri uri)>(
  (ref) =>
      (uri) => unawaited(
        launchUrl(
          uri,
          mode: uri.scheme == 'tel' ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        ).then<void>((_) {}, onError: (Object _) {}),
      ),
);

/// The Hospitals & Schemes tab, copied from the PWA (vda-mobile/src/components/PatientFacilitiesTab.tsx).
///
/// Hospitals and government schemes for the patient's registered area, with one search box for both.
/// The PWA builds this tab afresh each time it is opened (App.tsx:1455), so AppShell does the same: the
/// Hospitals view and an empty search box come back each time.
class FacilitiesTab extends ConsumerStatefulWidget {
  const FacilitiesTab({super.key});

  @override
  ConsumerState<FacilitiesTab> createState() => _FacilitiesTabState();
}

enum _Segment { facilities, schemes }

class _FacilitiesTabState extends ConsumerState<FacilitiesTab> {
  _Segment _segment = _Segment.facilities;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Opening the tab loads only if nothing was asked for this patient yet (App.tsx:231-235). Not in the PWA: the
    // phone's location, asked for when the app opened (AppShell); asked here only if it was not asked yet.
    Future.microtask(() async {
      if (!mounted) return;
      await ref.read(patientDirectoryControllerProvider.notifier).load();
      if (mounted) await ref.read(directionsControllerProvider.notifier).locate(ask: true);
    });
  }

  ProviderContainer? _container;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    // Leaving the tab stops a card's "सुनें", after the frame: providers cannot change while widgets are removed.
    final container = _container;
    if (container != null) {
      Future.microtask(() {
        try {
          final id = container.read(voiceControllerProvider).speakingMessageId;
          if (id != null && id.startsWith(placeSpeechId(''))) {
            container.read(voiceControllerProvider.notifier).stopText(id);
          }
        } on Object {
          // The app is closing: there is nothing left to stop.
        }
      });
    }
    super.dispose();
  }

  void _select(_Segment segment) {
    ref.read(chimePlayerProvider).play('start'); // Also when it is already selected (:78, :81).
    setState(() => _segment = segment);
  }

  /// The Retry button always loads again (App.tsx:1463-1466).
  void _retry() => unawaited(ref.read(patientDirectoryControllerProvider.notifier).load(force: true));

  void _open(Uri uri) => ref.read(directoryLinkOpenerProvider)(uri);

  @override
  Widget build(BuildContext context) {
    final text = ref.watch(languageProvider) == 'hi' ? FacilitiesTexts.hindi : FacilitiesTexts.english;
    final hi = identical(text, FacilitiesTexts.hindi);
    final directory = ref.watch(patientDirectoryControllerProvider);
    final scope = directory.scope;
    // From a village (chosen, or where the phone is) the village bar says so; "nearest to your location" is only for
    // straight-line distances from the phone.
    final fromPhone = directory.nearYou && ref.watch(directionsControllerProvider.select((d) => d.village == null));

    final List<Widget> content;
    switch (directory.status) {
      case DirectoryStatus.idle:
        content = const [];
      case DirectoryStatus.loading:
        content = [Text(text.loading, style: _textSm.copyWith(color: VdaColors.slate300))];
      case DirectoryStatus.error:
        content = [_ErrorCard(message: directory.error ?? '', retry: text.retry, onRetry: _retry)];
      case DirectoryStatus.ready when _segment == _Segment.facilities:
        // Not in the PWA: government hospitals only unless the patient asks for private ones too, nearest first
        // once their village is known, each with its distance and "रास्ता देखें".
        final directions = ref.watch(directionsControllerProvider);
        final trips = directions.trips;
        CentreTrip? tripOf(Facility facility) => trips.find(id: facility.id, name: facility.name);
        // Once the village is known, only centres we have the road route to (17 Dec, Harish): the others come back
        // when their route is ready.
        final matching = [
          for (final facility in searchFacilities(directory.facilities, _search.text))
            if (directions.village == null || (tripOf(facility)?.routed ?? false)) facility,
        ];
        final privateCount = matching.where((facility) => ownershipRank(facility) == 2).length;
        final searching = _search.text.trim().isNotEmpty;
        // "Find a service": once the village is known, the patient picks what they need and sees the centres that
        // offer it on a map and a list, instead of every hospital. Not while searching by name.
        // Picked here, or from "see all on the map" under a chat reply.
        final service = searching ? null : directions.catalogue.byId(ref.watch(selectedServiceProvider))?.id;
        final finder = directions.village == null || directions.catalogue.isEmpty || searching
            ? null
            : ServiceFinder(
                catalogue: directions.catalogue,
                selected: service,
                onSelect: (id) {
                  ref.read(chimePlayerProvider).play('start');
                  ref.read(selectedServiceProvider.notifier).select(id);
                },
                centres: directions.nearby,
                start: directions.villagePoint,
                hi: hi,
                onOpen: _open,
                mapBuilder: ref.watch(serviceMapBuilderProvider),
                now: ref.watch(clockProvider),
              );
        if (service != null) {
          content = [HospitalsVillageBar(privateCount: 0, searching: true, afterVillage: finder)];
          break;
        }
        // The nearest centres are shown above the list (HospitalsVillageBar): not again in it, under another
        // spelling ("PHC Mohna" and "P.H.C. Mohna").
        final shownAbove = directions.village != null && !searching
            ? {
                ...directions.homeCentres,
                for (final centre in NearestCentresSection.pick(
                  directions.nearby,
                  exclude: directions.homeCentres.toSet(),
                ))
                  centre.id,
              }
            : const <String>{};
        final facilities = nearestFirst([
          for (final facility in matching)
            if ((directions.includePrivate || ownershipRank(facility) != 2) &&
                !shownAbove.contains(tripOf(facility)?.id))
              facility,
        ], tripOf);
        content = [
          HospitalsVillageBar(privateCount: privateCount, searching: searching, afterVillage: finder),
          if (facilities.isEmpty) Text(text.emptyFacilities, style: _textSm.copyWith(color: VdaColors.slate400)),
          for (final facility in facilities)
            _FacilityRow(facility: facility, text: text, hi: hi, trip: tripOf(facility)),
        ];
      case DirectoryStatus.ready:
        final schemes = searchSchemes(directory.schemes, _search.text);
        content = [
          _EligibilityNotice(text: text.eligibility),
          if (schemes.isEmpty) Text(text.emptySchemes, style: _textSm.copyWith(color: VdaColors.slate400)),
          for (final scheme in schemes) _SchemeCard(scheme: scheme, text: text, onOpen: _open),
        ];
    }

    return ColoredBox(
      color: VdaColors.slate950,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (:72-75).
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: VdaColors.slate900.withValues(alpha: 0.9),
              border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text.title,
                  style: _textSm.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
                ),
                if (scope != null)
                  Text(
                    '${scope.district}, ${scope.state}${fromPhone ? ' · ${text.nearYou}' : ''}',
                    key: const Key('directory-scope'),
                    style: const TextStyle(fontSize: 11, height: 1.5, color: VdaColors.slate400),
                  ),
              ],
            ),
          ),
          // Hospitals / Government schemes (:77-84).
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: VdaColors.slate900.withValues(alpha: 0.8),
              border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _SegmentButton(
                    key: const Key('directory-hospitals'),
                    icon: LucideIcons.building2,
                    label: text.hospitals,
                    active: _segment == _Segment.facilities,
                    onTap: () => _select(_Segment.facilities),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _SegmentButton(
                    key: const Key('directory-schemes'),
                    icon: LucideIcons.award,
                    label: text.schemes,
                    active: _segment == _Segment.schemes,
                    onTap: () => _select(_Segment.schemes),
                  ),
                ),
              ],
            ),
          ),
          // Search box (:86-91). Unlike the form fields, its border does not light up on focus.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: VdaColors.slate900.withValues(alpha: 0.4),
              border: Border(bottom: BorderSide(color: VdaColors.slate800.withValues(alpha: 0.8))),
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _searchFocus.requestFocus,
              child: Container(
                height: 34, // py-2 + text-xs + the borders
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: VdaColors.slate900,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VdaColors.slate800),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.search, size: 16, color: VdaColors.slate400),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('directory-search'),
                        controller: _search,
                        focusNode: _searchFocus,
                        onChanged: (_) => setState(() {}),
                        style: _textXs.copyWith(color: Colors.white),
                        decoration: inputBoxDecoration(hint: text.search)
                            .copyWith(hintStyle: _textXs.copyWith(color: VdaColors.slate500)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The list (:93-140).
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(content, 12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// text-xs and text-sm, with Tailwind's line heights.
const _textXs = TextStyle(fontSize: 12, height: 16 / 12);
const _textSm = TextStyle(fontSize: 14, height: 20 / 14);

/// The PWA's `text-[11px]`, `text-[10px]` and `text-[9px]` keep the page's 1.5 line height.
TextStyle _small(double size, Color color) => TextStyle(fontSize: size, height: 1.5, color: color);

/// Tailwind `space-y-N`: a gap between the children that are there.
List<Widget> _spaced(List<Widget> children, double gap) => [
  for (final (index, child) in children.indexed) ...[if (index > 0) SizedBox(height: gap), child],
];

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({super.key, required this.icon, required this.label, required this.active, required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? VdaColors.slate950 : VdaColors.slate300;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? VdaColors.emerald500 : VdaColors.slate950.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: _textXs.copyWith(fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.retry, required this.onRetry});

  final String message;
  final String retry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.amber500.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: _textSm.copyWith(color: VdaColors.slate300)),
          const SizedBox(height: 12),
          _Chip(
            key: const Key('directory-retry'),
            icon: LucideIcons.refreshCw,
            iconColor: VdaColors.emerald300,
            label: retry,
            textColor: VdaColors.emerald300,
            fontWeight: FontWeight.w700,
            vertical: 8,
            gap: 6,
            onTap: onRetry,
          ),
        ],
      ),
    );
  }
}

/// A hospital of the district list, in the same row as the centres above it (21 Dec review: one look): the name, the
/// distance (by road from the village, or straight from the phone) and kind, "आयुष्मान कार्ड से इलाज" when it is on
/// the PM-JAY list, and round "Call" and "Way" (Google Maps) buttons.
class _FacilityRow extends ConsumerWidget {
  const _FacilityRow({required this.facility, required this.text, required this.hi, this.trip});

  final Facility facility;
  final FacilitiesTexts text;
  final bool hi;

  /// The road trip from the patient's village, when the centre is near it.
  final CentreTrip? trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = this.trip;
    final contact = facility.contactNumber;
    final kind = CareKind.of(level: trip?.level ?? '', government: ownershipRank(facility) != 2, name: facility.name);
    // Our own name when the centre is on our list, as in the rows above it ("Sub-Divisional Hospital Ballabgarh", "मोहना
    // प्राथमिक स्वास्थ्य केंद्र"), not the district list's spelling ("SUB DIVISINAL HOSPITAL BALLABGARH", "P.H.C. Mohna").
    final name = trip != null ? trip.label(hi: hi) : facility.name;
    final straightKm = facility.distanceKm;
    final kindName = kind.label(hi: hi);
    return HospitalRow(
      key: Key('facility-${facility.id}'),
      id: facility.id,
      keyPrefix: 'facility',
      name: name,
      distance: trip?.distance(hi: hi) ?? (straightKm == null ? '' : text.aboutKm(straightKm)),
      kindName: name.contains(kindName) ? null : kindName,
      kind: kind,
      note: facility.pmjayListed ? text.ayushman : null,
      hi: hi,
      onCall: contact == null || contact.isEmpty
          ? null
          : () => ref.read(directoryLinkOpenerProvider)(Uri(scheme: 'tel', path: contact)),
      onWay: trip != null
          ? () => openWay(ref, trip)
          : () => ref.read(directoryLinkOpenerProvider)(facilityMapsLink(facility)),
    );
  }
}

/// The amber line above the schemes (:123).
class _EligibilityNotice extends StatelessWidget {
  const _EligibilityNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.amber950.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VdaColors.amber500.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.shieldCheck, size: 16, color: VdaColors.amber100),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: _textXs.copyWith(color: VdaColors.amber100)),
          ),
        ],
      ),
    );
  }
}

/// A scheme (:126-137). Missing parts are left out; the links row is always there, even when empty.
class _SchemeCard extends StatelessWidget {
  const _SchemeCard({required this.scheme, required this.text, required this.onOpen});

  final HealthScheme scheme;
  final FacilitiesTexts text;
  final void Function(Uri uri) onOpen;

  static bool _has(String? value) => value != null && value.isNotEmpty;

  /// A bold label, then the value (`<strong>`), in the PWA's `text-[11px]`.
  static Widget _labelled(String label, String value, Color color) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: label,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        TextSpan(text: ' $value'),
      ],
    ),
    style: _small(11, color),
  );

  @override
  Widget build(BuildContext context) {
    final helpline = scheme.helpline;
    final officialUrl = scheme.officialUrl;
    return _Card(
      key: Key('scheme-${scheme.id}'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                scheme.name,
                style: _textSm.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
            const SizedBox(width: 8),
            // English in both languages, as in the PWA.
            _Tag(
              label: 'VERIFY ELIGIBILITY',
              size: 9,
              background: VdaColors.amber500.withValues(alpha: 0.1),
              color: VdaColors.amber300,
            ),
          ],
        ),
        if (_has(scheme.description))
          Text(scheme.description!, style: _textXs.copyWith(height: 1.625, color: VdaColors.slate300)),
        if (_has(scheme.benefitsDescription))
          Text(scheme.benefitsDescription!, style: _textXs.copyWith(color: VdaColors.slate300)),
        if (_has(scheme.eligibilityCriteria))
          _labelled(text.eligibility, scheme.eligibilityCriteria!, VdaColors.slate300),
        if (scheme.requiredDocuments.isNotEmpty)
          _labelled('${text.documents}:', scheme.requiredDocuments.join(', '), VdaColors.slate400),
        if (_has(scheme.applicationProcess))
          _labelled('${text.application}:', scheme.applicationProcess!, VdaColors.slate400),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (helpline != null && helpline.isNotEmpty)
                _Chip(
                  key: Key('scheme-helpline-${scheme.id}'),
                  icon: LucideIcons.phone,
                  iconColor: VdaColors.slate200,
                  label: helpline,
                  textColor: VdaColors.slate200,
                  vertical: 6,
                  gap: 4,
                  link: true,
                  onTap: () => onOpen(Uri(scheme: 'tel', path: helpline)),
                ),
              if (officialUrl != null && officialUrl.isNotEmpty)
                _Chip(
                  key: Key('scheme-official-${scheme.id}'),
                  icon: LucideIcons.externalLink,
                  iconColor: VdaColors.emerald300,
                  label: text.official,
                  textColor: VdaColors.emerald300,
                  vertical: 6,
                  gap: 4,
                  link: true,
                  onTap: () {
                    final uri = Uri.tryParse(officialUrl);
                    if (uri != null) onOpen(uri);
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// `p-4 rounded-2xl bg-slate-900 border border-slate-800 space-y-2.5`.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.slate800),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(children, 10)),
    );
  }
}

/// A small tag: `px-2 py-0.5 rounded`.
class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.size, required this.background, required this.color});

  final String label;
  final double size;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: _small(size, color)),
    );
  }
}

/// A slate-800 button or link with an icon: `px-3 rounded-xl bg-slate-800 text-xs`.
class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.textColor,
    required this.vertical,
    required this.gap,
    required this.onTap,
    this.fontWeight = FontWeight.w400,
    this.link = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color textColor;
  final double vertical;
  final double gap;
  final VoidCallback onTap;
  final FontWeight fontWeight;

  /// A link in the PWA (`<a href>`) rather than a button.
  final bool link;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: !link,
      link: link,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: vertical),
          decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(12)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              SizedBox(width: gap),
              Flexible(
                child: Text(
                  label,
                  style: _textXs.copyWith(fontWeight: fontWeight, color: textColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
