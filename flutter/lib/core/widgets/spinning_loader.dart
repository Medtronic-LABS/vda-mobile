import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// The spinning "loader circle" icon the PWA uses for every waiting state (lucide LoaderCircle + animate-spin).
class SpinningLoader extends StatefulWidget {
  const SpinningLoader({super.key, this.size = 16, required this.color});

  final double size;
  final Color color;

  @override
  State<SpinningLoader> createState() => _SpinningLoaderState();
}

class _SpinningLoaderState extends State<SpinningLoader> with SingleTickerProviderStateMixin {
  // Tailwind animate-spin: one full turn per second, linear.
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _spin,
      child: Icon(LucideIcons.loaderCircle, size: widget.size, color: widget.color),
    );
  }
}
