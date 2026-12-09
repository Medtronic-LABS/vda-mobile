import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_view.dart';

/// NEW DESIGN building blocks for the Medicines tab (Gaps 4 rows 25, 28, 51, 54; see parity/design_deviations.md):
/// body text of 18 sp, secondary text of 16 sp, buttons at least 56 dp high, and an icon with a word for every
/// status. The PWA's dark colours are kept, so the tab matches the rest of the app.
class MedStyles {
  MedStyles._();

  static const header = TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white);
  static const cardTitle = TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w700, color: Colors.white);
  static const body = TextStyle(fontSize: 18, height: 1.45, color: VdaColors.slate100);
  static const secondary = TextStyle(fontSize: 16, height: 1.4, color: VdaColors.slate300);
  static const button = TextStyle(fontSize: 17, height: 1.25, fontWeight: FontWeight.w700);
}

/// A rounded card.
class MedCard extends StatelessWidget {
  const MedCard({
    super.key,
    required this.child,
    this.color = VdaColors.slate900,
    this.borderColor = VdaColors.slate700,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
  });

  final Widget child;
  final Color color;
  final Color borderColor;
  final EdgeInsets padding;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

enum MedButtonKind { primary, warning, outline }

/// A big button with an icon and a word: at least 56 dp high and as wide as its parent allows.
class MedButton extends StatelessWidget {
  const MedButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.kind = MedButtonKind.primary,
    this.expand = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final MedButtonKind kind;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, border) = switch (kind) {
      MedButtonKind.primary => (VdaColors.emerald500, VdaColors.slate950, VdaColors.emerald500),
      MedButtonKind.warning => (VdaColors.amber400, VdaColors.slate950, VdaColors.amber400),
      MedButtonKind.outline => (Colors.transparent, VdaColors.slate100, VdaColors.slate500),
    };
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: expand ? double.infinity : null,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: foreground),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: MedStyles.button.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small tag with an icon and a word, for a status.
class MedTag extends StatelessWidget {
  const MedTag({super.key, required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The picture for a dose time: sunrise, sun, sunset or moon (Gaps 4 rows 25 and 28).
(IconData, Color) dosePeriodVisual(DosePeriod? period) => switch (period) {
  DosePeriod.morning => (LucideIcons.sunrise, VdaColors.amber200),
  DosePeriod.afternoon => (LucideIcons.sun, VdaColors.amber400),
  DosePeriod.evening => (LucideIcons.sunset, VdaColors.orange400),
  DosePeriod.night => (LucideIcons.moon, VdaColors.indigo300),
  null => (LucideIcons.clock, VdaColors.slate300),
};

/// The dose-time picture in a round badge.
class DosePeriodBadge extends StatelessWidget {
  const DosePeriodBadge({super.key, required this.period, this.size = 44});

  final DosePeriod? period;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = dosePeriodVisual(period);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.5, color: color),
      ),
    );
  }
}

/// "सुबह 8:00" / "Morning 8:00 AM" for a stored "HH:MM".
String doseTimeLabel(String time, List<String> periods, {required bool hi}) {
  final period = dosePeriodOf(time);
  final clock = clockText(time, hi: hi);
  return period == null ? clock : '${periods[period.index]} $clock';
}
