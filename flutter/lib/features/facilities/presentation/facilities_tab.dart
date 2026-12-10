import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_rules.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_texts.dart';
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
    // Opening the tab loads only if nothing was asked for this patient yet (App.tsx:231-235).
    Future.microtask(() {
      if (mounted) return ref.read(patientDirectoryControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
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

    final List<Widget> content;
    switch (directory.status) {
      case DirectoryStatus.idle:
        content = const [];
      case DirectoryStatus.loading:
        content = [Text(text.loading, style: _textSm.copyWith(color: VdaColors.slate300))];
      case DirectoryStatus.error:
        content = [_ErrorCard(message: directory.error ?? '', retry: text.retry, onRetry: _retry)];
      case DirectoryStatus.ready when _segment == _Segment.facilities:
        final facilities = searchFacilities(directory.facilities, _search.text);
        content = [
          if (facilities.isEmpty) Text(text.emptyFacilities, style: _textSm.copyWith(color: VdaColors.slate400)),
          for (final facility in facilities) _FacilityCard(facility: facility, text: text, hi: hi, onOpen: _open),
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
                    '${scope.district}, ${scope.state}',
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

/// A hospital (:106-116): name, tags, address, and "कॉल करें" when it has a number.
class _FacilityCard extends StatelessWidget {
  const _FacilityCard({required this.facility, required this.text, required this.hi, required this.onOpen});

  final Facility facility;
  final FacilitiesTexts text;
  final bool hi;
  final void Function(Uri uri) onOpen;

  @override
  Widget build(BuildContext context) {
    final type = facility.facilityType;
    final contact = facility.contactNumber;
    final address = [
      facility.address,
      facility.city,
      facility.district,
      facility.state,
    ].where((part) => part != null && part.isNotEmpty).join(', ');
    return _Card(
      key: Key('facility-${facility.id}'),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              facility.name,
              style: _textSm.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                // The tag is shown only when the server sent a facility type, even for a GOVERNMENT row (:110).
                if (type != null && type.isNotEmpty)
                  _Tag(
                    label: ownershipLabel(facility, hi: hi) ?? '',
                    size: 10,
                    background: VdaColors.slate800,
                    color: VdaColors.slate300,
                  ),
                if (facility.pmjayListed)
                  _Tag(
                    label: text.pmjay,
                    size: 10,
                    background: VdaColors.emerald500.withValues(alpha: 0.1),
                    color: VdaColors.emerald300,
                  ),
              ],
            ),
          ],
        ),
        if (address.isEmpty)
          const SizedBox.shrink()
        else
          Text(address, style: _textXs.copyWith(color: VdaColors.slate300)),
        if (contact != null && contact.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: _Chip(
              key: Key('facility-call-${facility.id}'),
              icon: LucideIcons.phone,
              iconColor: VdaColors.emerald400,
              label: text.call,
              textColor: VdaColors.slate200,
              fontWeight: FontWeight.w600,
              vertical: 8,
              gap: 6,
              link: true,
              onTap: () => onOpen(Uri(scheme: 'tel', path: contact)),
            ),
          ),
      ],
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
