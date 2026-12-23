import 'package:material_ui/material_ui.dart';

/// The PWA's Tailwind colours (vda-mobile uses the default Tailwind palette; dark theme only).
class VdaColors {
  VdaColors._();

  static const slate950 = Color(0xFF020617);
  static const slate900 = Color(0xFF0F172A);
  static const slate800 = Color(0xFF1E293B);
  static const slate700 = Color(0xFF334155);
  static const slate600 = Color(0xFF475569);
  static const slate500 = Color(0xFF64748B);
  static const slate400 = Color(0xFF94A3B8);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate100 = Color(0xFFF1F5F9);

  static const emerald950 = Color(0xFF022C22);
  static const emerald900 = Color(0xFF064E3B);
  static const emerald700 = Color(0xFF047857);
  static const emerald600 = Color(0xFF059669);
  static const emerald500 = Color(0xFF10B981);
  static const emerald400 = Color(0xFF34D399);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald100 = Color(0xFFD1FAE5);
  static const teal900 = Color(0xFF134E4A);
  static const teal500 = Color(0xFF14B8A6);
  static const teal400 = Color(0xFF2DD4BF);

  static const red950 = Color(0xFF450A0A);
  static const red900 = Color(0xFF7F1D1D);
  static const red500 = Color(0xFFEF4444);
  static const red400 = Color(0xFFF87171);
  static const red300 = Color(0xFFFCA5A5);
  static const red100 = Color(0xFFFEE2E2);
  static const red50 = Color(0xFFFEF2F2);

  static const amber950 = Color(0xFF451A03);
  static const amber500 = Color(0xFFF59E0B);
  static const amber400 = Color(0xFFFBBF24);
  static const amber300 = Color(0xFFFCD34D);
  static const amber100 = Color(0xFFFEF3C7);

  static const blue400 = Color(0xFF60A5FA);
  static const purple400 = Color(0xFFC084FC);

  // NEW DESIGN (Medicines tab dose-time pictures and states; see parity/design_deviations.md).
  static const amber200 = Color(0xFFFDE68A);
  static const orange400 = Color(0xFFFB923C);
  static const indigo300 = Color(0xFFA5B4FC);
  static const red200 = Color(0xFFFECACA);

  // NEW DESIGN (the kinds of health centre: one colour each, see care_kind.dart).
  static const sky400 = Color(0xFF38BDF8);
  static const violet400 = Color(0xFFA78BFA);
  static const pink400 = Color(0xFFF472B6);
}

/// Tailwind `font-mono` (used for the phone number, PIN and splash text).
const vdaMonoFont = 'monospace';

ThemeData buildVdaTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: VdaColors.slate950,
    colorScheme: const ColorScheme.dark(
      primary: VdaColors.emerald500,
      onPrimary: VdaColors.slate950,
      surface: VdaColors.slate950,
      onSurface: VdaColors.slate100,
      error: VdaColors.red500,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: VdaColors.emerald500,
      selectionColor: VdaColors.emerald500.withValues(alpha: 0.4),
      selectionHandleColor: VdaColors.emerald500,
    ),
    // The PWA has no tap ripples.
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
}
