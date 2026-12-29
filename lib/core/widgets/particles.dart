import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';

/// Soft brand-coloured particles drifting up and twinkling behind a screen.
/// Still when the phone asks for less motion; never takes a tap.
class FloatingParticles extends StatefulWidget {
  const FloatingParticles({super.key, this.count = 46, this.seed = 7});
  final int count, seed;

  @override
  State<FloatingParticles> createState() => _FloatingParticlesState();
}

class _Particle {
  _Particle(Random r)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      size = 1.6 + r.nextDouble() * 4.2,
      speed = .006 + r.nextDouble() * .018,
      sway = 6 + r.nextDouble() * 18,
      phase = r.nextDouble() * pi * 2,
      twinkle = .4 + r.nextDouble() * 1.2,
      kind = r.nextInt(10),
      tone = r.nextInt(3);
  final double x, y, size, speed, sway, phase, twinkle;

  /// 0–6 dot, 7–8 ring, 9 sparkle.
  final int kind;

  /// 0 gold, 1 teal, 2 navy/cream.
  final int tone;
}

class _FloatingParticlesState extends State<FloatingParticles> with SingleTickerProviderStateMixin {
  late final List<_Particle> _ps = List.generate(widget.count, (_) => _Particle(_rand));
  late final Random _rand = Random(widget.seed);
  late final Ticker _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6);
  final _t = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still in tests (a never-ending animation would keep them waiting) and for less motion.
    if (calm(context) || Platform.environment.containsKey('FLUTTER_TEST')) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _Painter(_ps, _t, DJ.isDark),
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.ps, this.t, this.dark) : super(repaint: t);
  final List<_Particle> ps;
  final ValueNotifier<double> t;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final time = t.value;
    final paint = Paint()..isAntiAlias = true;
    for (final p in ps) {
      // Rises slowly and wraps around; sways side to side.
      final y = ((p.y - time * p.speed) % 1.0 + 1.0) % 1.0;
      final x = p.x * size.width + sin(time * .6 + p.phase) * p.sway;
      final c = Offset(x, y * (size.height + 40) - 20);
      final glow = .45 + .55 * (0.5 + 0.5 * sin(time * p.twinkle + p.phase));
      // Fades near the top and bottom edges.
      final edge = (min(y, 1 - y) * 6).clamp(0.0, 1.0);
      final base = switch (p.tone) {
        0 => DJ.gold,
        1 => DJ.brandTeal,
        _ => dark ? DJ.cream : DJ.brandNavy,
      };
      final a = (dark ? .7 : .55) * glow * edge;
      if (a <= .01) continue;
      paint.color = base.withValues(alpha: a);
      switch (p.kind) {
        case 9:
          // A little four-point sparkle.
          final s = p.size * 1.7;
          final path = Path()
            ..moveTo(c.dx, c.dy - s)
            ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
            ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s)
            ..close();
          paint.style = PaintingStyle.fill;
          canvas.drawPath(path, paint);
        case 7 || 8:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2;
          canvas.drawCircle(c, p.size * 1.3, paint);
        default:
          paint.style = PaintingStyle.fill;
          canvas.drawCircle(c, p.size / 2, paint);
          // A soft halo around the bigger dots.
          if (p.size > 4) {
            paint.color = base.withValues(alpha: a * .25);
            canvas.drawCircle(c, p.size * 1.4, paint);
          }
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.dark != dark || old.ps != ps;
}
