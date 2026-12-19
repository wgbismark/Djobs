import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:djobs/core/theme/tokens.dart';

/// The opening moment. Starts exactly where the native launch screen leaves off
/// (the mark, 96 px, centred on paper), then:
///   the mark breathes and the gold tick draws itself → a soft ring ripples out →
///   the mark glides up and D–JOBS rises letter by letter → the tagline fades in →
///   when the app is ready, the splash lifts away (zoom + fade) to reveal it.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.ready, required this.child});

  /// The app underneath can be shown (e.g. the saved sign-in has been checked).
  final bool ready;
  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  bool _gone = false, _forced = false;
  Timer? _safety;

  /// Never keep someone on the splash because the server is slow.
  bool get _ready => widget.ready || _forced;

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(_maybeLeave);
    _safety = Timer(const Duration(seconds: 6), () {
      if (!mounted) return;
      setState(() => _forced = true);
      _maybeLeave();
    });
    _exit.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _gone = true);
    });
  }

  @override
  void didUpdateWidget(SplashGate old) {
    super.didUpdateWidget(old);
    if (widget.ready) _maybeLeave();
  }

  void _maybeLeave() {
    if (!mounted || !_ready || !_intro.isCompleted || _exit.isAnimating || _exit.isCompleted) return;
    _exit.forward();
  }

  @override
  void dispose() {
    _safety?.cancel();
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      if (!_intro.isCompleted) _intro.value = 1;
      return _ready ? widget.child : const _SplashArt(t: 1);
    }
    if (_gone) return widget.child;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The app waits underneath and settles in as the splash lifts.
          if (_ready)
            AnimatedBuilder(
              animation: _exit,
              builder: (_, c) {
                final e = Curves.easeOutCubic.transform(_exit.value);
                return Opacity(opacity: e, child: Transform.scale(scale: .94 + .06 * e, child: c));
              },
              child: widget.child,
            ),
          AnimatedBuilder(
            animation: Listenable.merge([_intro, _exit]),
            builder: (_, _) {
              final e = Curves.easeInCubic.transform(_exit.value);
              return IgnorePointer(
                ignoring: _exit.value > .3,
                child: Opacity(
                  opacity: 1 - e,
                  child: Transform.scale(scale: 1 + .18 * e, child: _SplashArt(t: _intro.value)),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The splash picture at intro progress [t] (0–1).
class _SplashArt extends StatelessWidget {
  const _SplashArt({required this.t});
  final double t;

  static double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    // Light by default, like the app; same paper colour as the native launch screen.
    const paper = Color(0xFFF6F7F8);
    const ink = Color(0xFF111113);
    final breathe = _seg(t, 0, .22, Curves.easeOutBack); // 1 → 1.08 → 1
    final tick = _seg(t, .12, .42);
    final ring = _seg(t, .2, .7, Curves.easeOut);
    final glide = _seg(t, .38, .72, Curves.easeInOutCubic);
    final words = _seg(t, .5, .95);
    final tag = _seg(t, .72, 1);
    final scale = 1 + .08 * math.sin(breathe * math.pi) - .16 * glide;

    return ColoredBox(
      color: paper,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // soft gold glow that breathes behind the mark
          Transform.translate(
            offset: Offset(0, -56 * glide),
            child: Opacity(
              opacity: (1 - ring) * .9,
              child: Container(
                width: 96 + 220 * ring,
                height: 96 + 220 * ring,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DJ.gold.withValues(alpha: .55), width: 2.5 * (1 - ring) + .5)),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(0, -56 * glide),
            child: Transform.scale(
              scale: scale,
              child: CustomPaint(size: const Size(96, 96), painter: _MarkPainter(tick: tick, ink: ink)),
            ),
          ),
          // D–JOBS, letter by letter
          Transform.translate(
            offset: const Offset(0, 34),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, ch) in 'D–JOBS'.split('').indexed)
                  () {
                    final k = ((words * 1.6) - i * .12).clamp(0.0, 1.0);
                    final e = Curves.easeOutBack.transform(k);
                    return Opacity(
                      opacity: k,
                      child: Transform.translate(
                        offset: Offset(0, 22 * (1 - e)),
                        child: Text(
                          ch,
                          style: dj(34, weight: 850, width: 112, color: ch == '–' ? DJ.gold : ink, spacing: -0.02, height: 1, family: DJ.brandFont),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
          Transform.translate(
            offset: Offset(0, 78 + 10 * (1 - tag)),
            child: Opacity(
              opacity: tag,
              child: Text('Trusted help for every home job', style: dj(15, weight: 600, color: const Color(0xFF6B7280))),
            ),
          ),
          // a thin loading sweep at the bottom
          Positioned(
            bottom: 64,
            child: Opacity(
              opacity: tag,
              child: SizedBox(
                width: 64,
                height: 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: _Sweep(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sweep extends StatefulWidget {
  @override
  State<_Sweep> createState() => _SweepState();
}

class _SweepState extends State<_Sweep> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => CustomPaint(painter: _SweepPainter(_c.value)),
  );
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.v);
  final double v;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0x1F111113));
    final x = (v * 1.6 - .3) * s.width;
    c.drawRect(Rect.fromLTWH(x, 0, s.width * .35, s.height), Paint()..color = DJ.gold);
  }

  @override
  bool shouldRepaint(_SweepPainter o) => o.v != v;
}

/// The home-D mark (same geometry as DjMark), with the gold tick drawn to [tick].
class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.tick, required this.ink});
  final double tick;
  final Color ink;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100);
    final body = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(12, 10)
      ..lineTo(50, 10)
      ..arcToPoint(const Offset(50, 90), radius: const Radius.circular(40))
      ..lineTo(12, 90)
      ..close()
      ..moveTo(31, 48)
      ..lineTo(50, 29)
      ..lineTo(69, 48)
      ..lineTo(69, 72)
      ..lineTo(31, 72)
      ..close();
    c.drawPath(body, Paint()..color = ink);
    final tickPath = Path()
      ..moveTo(40.5, 58)
      ..lineTo(47, 64.5)
      ..lineTo(60, 51.5);
    final p = Paint()
      ..color = DJ.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // The native launch screen already shows the tick, so it is never blank:
    // it fades to a faint ghost and redraws, which reads as the tick "writing" itself.
    if (tick < .05) {
      c.drawPath(tickPath, Paint()
        ..color = DJ.gold.withValues(alpha: 1 - tick * 20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);
    }
    for (final m in tickPath.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * tick), p);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter o) => o.tick != tick;
}
