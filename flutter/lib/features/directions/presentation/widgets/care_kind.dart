import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// The kind of place a centre is, shown the same way on every card, on the way and on the map: one picture and one
/// colour per kind, and its plain name. Not in the PWA: patients who do not read well go by the picture and colour.
enum CareKind {
  subCentre(LucideIcons.housePlus, VdaColors.sky400, 'उप स्वास्थ्य केंद्र', 'Sub-centre', 'SC'),
  primary(LucideIcons.stethoscope, VdaColors.emerald400, 'प्राथमिक स्वास्थ्य केंद्र', 'Primary Health Centre', 'PHC'),
  community(LucideIcons.hospital, VdaColors.violet400, 'सामुदायिक स्वास्थ्य केंद्र', 'Community Health Centre', 'CHC'),
  subDivisional(LucideIcons.hospital, VdaColors.orange400, 'उप-मंडल अस्पताल', 'Sub-divisional hospital', 'SDH'),
  district(LucideIcons.hospital, VdaColors.orange400, 'ज़िला अस्पताल', 'District hospital', 'DH'),
  // The level is not known (and, from the district list, not always the owner either): said plainly.
  hospital(LucideIcons.hospital, VdaColors.slate300, 'अस्पताल', 'Hospital', ''),
  private(LucideIcons.building, VdaColors.slate400, 'निजी अस्पताल', 'Private hospital', '');

  const CareKind(this.icon, this.color, this.hi, this.en, this.short);

  final IconData icon;
  final Color color;
  final String hi;
  final String en;

  /// SC, PHC, CHC, SDH or DH: shown small after the plain name, as people also know them by it.
  final String short;

  String label({required bool hi}) => hi ? this.hi : en;

  /// From the directions data's level (SHC, PHC, CHC, SDH, DH); else guessed from the name, as the district list
  /// from the backend has no level ("P.H.C. Mohna", "B K Civil Hospital").
  static CareKind of({required String level, required bool government, String name = ''}) {
    if (!government) return private;
    return switch (level.toUpperCase()) {
      'SHC' || 'SC' || 'HWC' => subCentre,
      'PHC' || 'UPHC' => primary,
      'CHC' => community,
      'SDH' => subDivisional,
      'DH' => district,
      _ => _fromName(name),
    };
  }

  static CareKind _fromName(String name) {
    final n = name.toLowerCase();
    if (RegExp(r'sub.?divisional|(^|[^a-z])sdh([^a-z]|$)').hasMatch(n)) return subDivisional;
    if (RegExp(r'district hospital|civil hospital|(^|[^a-z])dh([^a-z]|$)').hasMatch(n)) return district;
    if (RegExp(r'(^|[^a-z])c\.?\s?h\.?\s?c([^a-z]|$)|community health').hasMatch(n)) return community;
    if (RegExp(r'(^|[^a-z])u?p\.?\s?h\.?\s?c|primary health').hasMatch(n)) return primary;
    if (RegExp(r'sub.?cent(re|er)|(^|[^a-z])(shc|hwc)([^a-z]|$)').hasMatch(n)) return subCentre;
    return hospital;
  }
}

/// The kind's picture in its colour: a rounded square at the left of a card.
class KindTile extends StatelessWidget {
  const KindTile({super.key, required this.kind, this.size = 48});

  final CareKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: kind.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: kind.color.withValues(alpha: 0.45)),
      ),
      child: Icon(kind.icon, size: size * 0.5, color: kind.color),
    );
  }
}

/// The plain name in the kind's colour, then the short one people also know ("प्राथमिक स्वास्थ्य केंद्र · PHC").
class KindLabel extends StatelessWidget {
  const KindLabel({super.key, required this.kind, required this.hi, this.size = 13});

  final CareKind kind;
  final bool hi;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: kind.label(hi: hi),
        children: [
          if (kind.short.isNotEmpty)
            TextSpan(
              text: ' · ${kind.short}',
              style: TextStyle(fontSize: size - 2, fontWeight: FontWeight.w600, color: VdaColors.slate400),
            ),
        ],
      ),
      style: TextStyle(fontSize: size, height: 1.4, fontWeight: FontWeight.w700, color: kind.color),
    );
  }
}

/// "3 किमी" as it should be said: "3 किलोमीटर". The voice reads short forms letter by letter.
String spokenDistance(String distance) => distance
    .replaceAll('किमी', 'किलोमीटर')
    .replaceAllMapped(RegExp(r'(\d) ?मी(?![a-zA-Zऀ-ॿ])'), (m) => '${m[1]} मीटर')
    .replaceAllMapped(RegExp(r'(\d) ?km\b'), (m) => '${m[1]} kilometres')
    .replaceAllMapped(RegExp(r'(\d) ?m\b'), (m) => '${m[1]} metres');
