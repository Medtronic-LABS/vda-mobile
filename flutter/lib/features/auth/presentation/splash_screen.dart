import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// Shown while the saved login is checked (PWA App.tsx:1303-1312).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  // Tailwind animate-pulse: opacity 1 → 0.5 → 1 every 2 s, cubic-bezier(0.4, 0, 0.6, 1).
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat(reverse: true);
  late final Animation<double> _opacity = Tween(
    begin: 1.0,
    end: 0.5,
  ).animate(CurvedAnimation(parent: _pulse, curve: const Cubic(0.4, 0, 0.6, 1)));

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VdaColors.slate950,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: _opacity,
              child: const Icon(LucideIcons.sparkles, size: 32, color: VdaColors.emerald400),
            ),
            const SizedBox(height: 12),
            const Text(
              'SEHAT SAATHI',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                fontFamily: vdaMonoFont,
                letterSpacing: 0.6,
                color: VdaColors.emerald400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
