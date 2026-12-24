import 'package:material_ui/material_ui.dart';

/// Tailwind `animate-pulse`: the child fades to half and back every 2 s, cubic-bezier(0.4, 0, 0.6, 1).
class TailwindPulse extends StatefulWidget {
  const TailwindPulse({super.key, required this.child});

  final Widget child;

  @override
  State<TailwindPulse> createState() => _TailwindPulseState();
}

class _TailwindPulseState extends State<TailwindPulse> with SingleTickerProviderStateMixin {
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
  Widget build(BuildContext context) => FadeTransition(opacity: _opacity, child: widget.child);
}

/// Tailwind `animate-ping`: every second the child grows to twice its size and fades out by 75 % of the way,
/// cubic-bezier(0, 0, 0.2, 1).
class TailwindPing extends StatefulWidget {
  const TailwindPing({super.key, required this.child});

  final Widget child;

  @override
  State<TailwindPing> createState() => _TailwindPingState();
}

class _TailwindPingState extends State<TailwindPing> with SingleTickerProviderStateMixin {
  late final AnimationController _ping = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat();
  late final Animation<double> _progress = CurvedAnimation(parent: _ping, curve: const Cubic(0, 0, 0.2, 1));

  @override
  void dispose() {
    _ping.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) {
      final t = (_progress.value / 0.75).clamp(0.0, 1.0);
      return Opacity(
        opacity: 1 - t,
        child: Transform.scale(scale: 1 + t, child: child),
      );
    },
  );
}
