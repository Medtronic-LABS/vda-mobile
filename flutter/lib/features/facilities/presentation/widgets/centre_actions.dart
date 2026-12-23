import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/listen_button.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/place_card.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_sheet.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_finder.dart';

/// The way to a centre opens in the patient's own Google Maps app, which draws the road and speaks the turns. The app
/// itself gives no directions (21 Dec 2026, Harish: "Google Maps is perfectly doing these things").
void openWay(WidgetRef ref, CentreTrip centre) =>
    ref.read(directoryLinkOpenerProvider)(googleMapsLink(centre, area: _area(ref)));

/// "Faridabad, Haryana", the patient's district: added to a centre's name when Google Maps has to find it by name.
String _area(WidgetRef ref) {
  final user = ref.read(authControllerProvider).user;
  if (user == null) return '';
  return [user.district, user.state].where((part) => part.isNotEmpty).join(', ');
}

/// The kind of centre after its distance, unless the name already says it ("मोहना प्राथमिक स्वास्थ्य केंद्र").
String? _kindLine(CentreTrip centre, CareKind kind, bool hi, {bool byShortName = false}) {
  final kindName = kind.label(hi: hi);
  final name = centre.label(hi: hi);
  if (name.contains(kindName)) return null;
  // In a row with the kind's picture, "PHC Chhainsa" already says it: no "Primary Health Centre" cut short after it.
  if (byShortName && kind.short.isNotEmpty && RegExp('(^|\\s)${kind.short}(\\s|\$)').hasMatch(name)) return null;
  return kindName;
}

/// Dials a number: a centre's, or 108.
void callNumber(WidgetRef ref, String number) =>
    ref.read(directoryLinkOpenerProvider)(Uri(scheme: 'tel', path: number));

/// The words on the buttons and the lines of the hospital lists.
class CentreTexts {
  const CentreTexts({required this.hi});

  final bool hi;

  String get call => hi ? 'कॉल करें' : 'Call';
  String get way => hi ? 'रास्ता' : 'Way';
  String get showWay => hi ? 'रास्ता देखें' : 'Show way';
  String get nearest => hi ? 'सबसे पास' : 'Nearest';
  String get callFirst => hi
      ? 'जाने से पहले फ़ोन करके पूछ लें: सेवा हर दिन नहीं चलती।'
      : 'Call before you go: the service may not run every day.';
  String showMore(int count) => hi ? '$count और देखें' : 'Show $count more';
  String get showLess => hi ? 'कम दिखाएँ' : 'Show less';
}

/// The nearest centre, first and large: the answer to "where do I go?", with "Call" and "Show way" as big buttons.
/// For a centre on Dr. Garima's list, also when: the chosen service's days and times (or the centre's main one) and
/// whether it is open now, and a link to its page with all its services.
class NearestCentreHero extends ConsumerWidget {
  const NearestCentreHero({super.key, required this.centre, required this.hi, this.title, this.serviceId});

  final CentreTrip centre;
  final bool hi;

  /// Over the name: "सबसे पास" unless said otherwise ("सबसे पास: एक्स-रे").
  final String? title;

  /// The service the patient chose; null for the centre in general.
  final String? serviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = CentreTexts(hi: hi);
    final kind = CareKind.of(level: centre.level, government: centre.government, name: centre.name);
    final phone = centre.phone;
    final offer = serviceId != null ? centre.offerFor(serviceId!) : centre.mainOffer;
    return Container(
      key: Key('nearest-hero-${centre.id}'),
      padding: const EdgeInsets.all(14),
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
              const Icon(LucideIcons.star, size: 15, color: VdaColors.emerald300),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title ?? text.nearest,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: VdaColors.emerald300),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KindTile(kind: kind, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      centre.label(hi: hi),
                      style: const TextStyle(
                        fontSize: 18,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: centre.distance(hi: hi),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          if (_kindLine(centre, kind, hi) case final kindName?) TextSpan(text: '  ·  $kindName'),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14.5, height: 1.3, color: VdaColors.slate300),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // "सुनें", for patients who do not read well: the name, its kind and how far it is.
              ListenButton(
                key: Key('hero-listen-${centre.id}'),
                id: placeSpeechId(centre.id),
                speech: placeSpeech(
                  name: centre.label(hi: hi),
                  kind: kind,
                  hi: hi,
                  distance: centre.distance(hi: hi),
                  text: DirectionsTexts.of(hi ? 'hi' : 'en'),
                ),
                text: DirectionsTexts.of(hi ? 'hi' : 'en'),
              ),
            ],
          ),
          if (offer != null) ...[
            const SizedBox(height: 12),
            Container(
              key: Key('hero-when-${centre.id}'),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: VdaColors.slate950.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: VdaColors.slate700),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    offer.label(hi: hi),
                    style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  ServiceTimeLine(offer: offer, hi: hi),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (phone != null && phone.isNotEmpty) ...[
                Expanded(
                  child: WideButton(
                    key: Key('hero-call-${centre.id}'),
                    icon: LucideIcons.phone,
                    label: text.call,
                    filled: false,
                    onTap: () => callNumber(ref, phone),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: WideButton(
                  key: Key('hero-way-${centre.id}'),
                  icon: LucideIcons.navigation,
                  label: text.showWay,
                  filled: true,
                  onTap: () => openWay(ref, centre),
                ),
              ),
            ],
          ),
          if (centre.listed)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: CentreDetailsLink(
                  key: Key('hero-details-${centre.id}'),
                  hi: hi,
                  onTap: () => showCentreSheet(context, centre),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A centre near the village as one row: its pin's number on the map, name, distance and kind, and round "Call" and
/// "Way" buttons. For a centre on Dr. Garima's list, also when (the chosen service, or its main one) and a tap to its
/// page.
class CentreListRow extends ConsumerWidget {
  const CentreListRow({
    super.key,
    required this.centre,
    required this.hi,
    this.number,
    this.serviceId,
    this.tag,
    this.divider = true,
  });

  final CentreTrip centre;
  final bool hi;

  /// Its pin's number on the map, when there is a map.
  final int? number;

  /// The service the patient chose; null for the centre in general.
  final String? serviceId;

  /// A word over the name ("आपका उप-केंद्र").
  final String? tag;

  /// The thin line under the row; not under the last row of a card.
  final bool divider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = CareKind.of(level: centre.level, government: centre.government, name: centre.name);
    final phone = centre.phone;
    final offer = serviceId != null ? centre.offerFor(serviceId!) : centre.mainOffer;
    return HospitalRow(
      key: Key('centre-row-${centre.id}'),
      id: centre.id,
      keyPrefix: 'row',
      name: centre.label(hi: hi),
      distance: centre.distance(hi: hi),
      kindName: _kindLine(centre, kind, hi, byShortName: number == null),
      number: number,
      numberColour: kind.color,
      kind: kind,
      hi: hi,
      tag: tag,
      divider: divider,
      schedule: offer == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (serviceId == null)
                  Text(
                    offer.label(hi: hi),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: VdaColors.slate300),
                  ),
                ServiceTimeLine(offer: offer, hi: hi, size: 12.5),
              ],
            ),
      onOpen: centre.listed ? () => showCentreSheet(context, centre) : null,
      onCall: phone == null || phone.isEmpty ? null : () => callNumber(ref, phone),
      onWay: () => openWay(ref, centre),
    );
  }
}

/// One hospital as a row (21 Dec review: one look for every list): the name, the distance in bold with the kind of
/// place, a small grey [note] ("आयुष्मान कार्ड से इलाज"), and round "Call" (when it has a number) and "Way" buttons.
class HospitalRow extends StatelessWidget {
  const HospitalRow({
    super.key,
    required this.id,
    required this.keyPrefix,
    required this.name,
    required this.distance,
    required this.kindName,
    required this.hi,
    required this.onWay,
    this.onCall,
    this.note,
    this.number,
    this.numberColour = VdaColors.slate300,
    this.tag,
    this.schedule,
    this.onOpen,
    this.divider = true,
    this.kind,
  });

  /// For the buttons' keys: `<keyPrefix>-call-<id>` and `<keyPrefix>-way-<id>`.
  final String id;
  final String keyPrefix;
  final String name;

  /// Empty when not known.
  final String distance;
  final String? kindName;
  final bool hi;
  final VoidCallback onWay;
  final VoidCallback? onCall;
  final String? note;
  final int? number;
  final Color numberColour;

  /// A word over the name ("आपका उप-केंद्र").
  final String? tag;

  /// When the service runs ([ServiceTimeLine]), under the distance.
  final Widget? schedule;

  /// Opens the centre's page: the name and lines are then a button, with "All services and times" under them.
  final VoidCallback? onOpen;

  /// The thin line under the row.
  final bool divider;

  /// The kind of place: its picture in its colour at the left (when the row has no map number), and the [tag] in
  /// its colour.
  final CareKind? kind;

  @override
  Widget build(BuildContext context) {
    final text = CentreTexts(hi: hi);
    final kind = this.kind;
    final kindName = this.kindName;
    final note = this.note;
    final tag = this.tag;
    final schedule = this.schedule;
    final onOpen = this.onOpen;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tag != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: (kind?.color ?? VdaColors.emerald300).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tag,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
                color: kind?.color ?? VdaColors.emerald300,
              ),
            ),
          ),
          const SizedBox(height: 5),
        ],
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white),
        ),
        if (distance.isNotEmpty || kindName != null) ...[
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                if (distance.isNotEmpty)
                  TextSpan(
                    text: distance,
                    style: const TextStyle(fontWeight: FontWeight.w800, color: VdaColors.slate100),
                  ),
                if (kindName != null) TextSpan(text: distance.isEmpty ? kindName : '  ·  $kindName'),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, height: 1.3, color: VdaColors.slate400),
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: 2),
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, height: 1.3, color: VdaColors.emerald300),
          ),
        ],
      ],
    );
    // When it runs and the way to its page go under the whole row, as wide as the card (a Hindi time on one line), in
    // line with the name; the picture and the buttons stay level with the name.
    final more = schedule == null && onOpen == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?schedule,
              if (onOpen != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          CentreSheetTexts(hi: hi).allServices,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: VdaColors.emerald300,
                          ),
                        ),
                      ),
                      const Icon(LucideIcons.chevronRight, size: 14, color: VdaColors.emerald300),
                    ],
                  ),
                ),
            ],
          );
    Widget opens(Widget child, {Key? key}) => onOpen == null
        ? child
        : Semantics(
            button: true,
            child: InkWell(
              key: key,
              onTap: onOpen,
              borderRadius: BorderRadius.circular(10),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: child),
            ),
          );
    final indent = number != null ? 36.0 : (kind != null ? 50.0 : 0.0);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: divider ? const Border(bottom: BorderSide(color: VdaColors.slate800)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (number case final number?) ...[
                NumberDot(number: number, colour: numberColour, size: 26),
                const SizedBox(width: 10),
              ] else if (kind != null) ...[
                KindTile(kind: kind, size: 38),
                const SizedBox(width: 12),
              ],
              Expanded(child: opens(details, key: Key('$keyPrefix-open-$id'))),
              if (onCall case final onCall?) ...[
                const SizedBox(width: 6),
                RoundAction(key: Key('$keyPrefix-call-$id'), icon: LucideIcons.phone, label: text.call, onTap: onCall),
              ],
              const SizedBox(width: 2),
              RoundAction(
                key: Key('$keyPrefix-way-$id'),
                icon: LucideIcons.navigation,
                label: text.way,
                color: VdaColors.sky400,
                onTap: onWay,
              ),
            ],
          ),
          if (more != null)
            Padding(
              padding: EdgeInsets.only(left: indent, top: 4),
              child: opens(more),
            ),
        ],
      ),
    );
  }
}

/// "Call before you go": the list is a guide, not a promise that the service runs today.
class CallFirstLine extends StatelessWidget {
  const CallFirstLine({super.key, required this.hi, this.note = ''});

  final bool hi;

  /// The service list's own line ("Days and times are from our health team's list ... call before you go"), when
  /// there is one.
  final String note;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('call-first'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(LucideIcons.phoneCall, size: 15, color: VdaColors.amber300),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            note.isNotEmpty ? note : CentreTexts(hi: hi).callFirst,
            style: const TextStyle(fontSize: 13, height: 1.35, color: VdaColors.amber100),
          ),
        ),
      ],
    );
  }
}

/// A big button with its words: "कॉल करें", "रास्ता देखें".
class WideButton extends StatelessWidget {
  const WideButton({super.key, required this.icon, required this.label, required this.filled, required this.onTap});

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = filled ? VdaColors.slate950 : VdaColors.emerald300;
    return Semantics(
      button: true,
      child: Material(
        color: filled ? VdaColors.emerald500 : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: filled ? BorderSide.none : const BorderSide(color: VdaColors.emerald500),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: foreground),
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
