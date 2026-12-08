import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Light snow falling over its parent. Purely decorative: ignores touches and
/// repaints on its own layer, so the card under it is not rebuilt per frame.
class Snowfall extends StatefulWidget {
  final int flakeCount;
  final Color color;

  const Snowfall({super.key, this.flakeCount = 22, this.color = Colors.white});

  /// Widget tests settle animations with pumpAndSettle; an endless snowfall would
  /// never settle, so under `flutter test` the flakes stay still.
  static bool animate = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _Flake {
  final double x; // 0..1 across the width
  final double phase; // 0..1 start offset along the fall
  final double radius;
  final double speed; // full heights per second
  final double sway; // horizontal amplitude, px
  final double opacity;

  const _Flake(this.x, this.phase, this.radius, this.speed, this.sway, this.opacity);
}

class _SnowfallState extends State<Snowfall> with SingleTickerProviderStateMixin {
  late final List<_Flake> _flakes;
  late final Ticker _ticker;
  final ValueNotifier<double> _seconds = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    // Fixed seed: the same pattern on every launch, no jumps on rebuild
    final rnd = math.Random(2027);
    _flakes = List.generate(widget.flakeCount, (_) {
      return _Flake(
        rnd.nextDouble(),
        rnd.nextDouble(),
        0.8 + rnd.nextDouble() * 1.8,
        0.06 + rnd.nextDouble() * 0.08,
        3 + rnd.nextDouble() * 6,
        0.2 + rnd.nextDouble() * 0.4,
      );
    });
    _ticker = createTicker((elapsed) => _seconds.value = elapsed.inMicroseconds / 1e6);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final shouldRun = Snowfall.animate && !reduceMotion;
    if (shouldRun && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SnowPainter(_flakes, _seconds, widget.color),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Flake> flakes;
  final ValueNotifier<double> seconds;
  final Color color;

  _SnowPainter(this.flakes, this.seconds, this.color) : super(repaint: seconds);

  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    final paint = Paint();
    for (final f in flakes) {
      // Fall from just above the top to just below the bottom, then wrap
      final progress = (f.phase + t * f.speed) % 1.0;
      final y = -6 + progress * (size.height + 12);
      final x = f.x * size.width + math.sin((t * 0.8 + f.phase * 6.28)) * f.sway;
      paint.color = color.withValues(alpha: f.opacity);
      canvas.drawCircle(Offset(x, y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.color != color || old.flakes != flakes;
}

/// A string of twinkling bulbs hanging along the top edge of a card.
class Garland extends StatefulWidget {
  final double height;
  const Garland({super.key, this.height = 14});

  static const bulbColors = [
    Color(0xFFFF5A5F), // red
    Color(0xFFFFC53D), // gold
    Color(0xFF4ADE80), // green
    Color(0xFF60A5FA), // blue
  ];

  @override
  State<Garland> createState() => _GarlandState();
}

class _GarlandState extends State<Garland> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (Snowfall.animate && !reduceMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(painter: _GarlandPainter(_controller)),
        ),
      ),
    );
  }
}

class _GarlandPainter extends CustomPainter {
  final Animation<double> animation;
  _GarlandPainter(this.animation) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 26.0;
    final count = math.max(2, (size.width / spacing).floor());
    final step = size.width / count;
    final sag = size.height * 0.45;

    // The wire: shallow arcs between hanging points
    final wire = Path()..moveTo(0, 1);
    for (var i = 0; i < count; i++) {
      final x0 = i * step;
      wire.quadraticBezierTo(x0 + step / 2, 1 + sag * 2, x0 + step, 1);
    }
    canvas.drawPath(
      wire,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.35),
    );

    // Bulbs at the bottom of each arc, twinkling out of step with each other
    final t = animation.value;
    for (var i = 0; i < count; i++) {
      final x = i * step + step / 2;
      final y = 1 + sag; // lowest point of the quadratic arc
      final color = Garland.bulbColors[i % Garland.bulbColors.length];
      final glow = 0.55 + 0.45 * (0.5 + 0.5 * math.sin((t + i * 0.37) * 2 * math.pi));
      canvas.drawCircle(
        Offset(x, y + 3),
        6,
        Paint()
          ..color = color.withValues(alpha: 0.35 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y + 3), width: 5, height: 7), const Radius.circular(3)),
        Paint()..color = Color.lerp(color.withValues(alpha: 0.5), color, glow)!,
      );
    }
  }

  @override
  bool shouldRepaint(_GarlandPainter old) => false;
}
