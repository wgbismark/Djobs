import 'dart:math';

import 'package:flutter/material.dart';

import 'package:djobs/core/theme/tokens.dart';

/// Shared motion kit. Everything here goes still when the phone asks for
/// reduced motion.
bool calm(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Page push: the new page lifts in (fade + scale + rise).
Future<T?> djPush<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      transitionDuration: Duration(milliseconds: calm(context) ? 0 : 440),
      reverseTransitionDuration: Duration(milliseconds: calm(context) ? 0 : 280),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: DJ.sheetCurve, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: const Interval(0, .55)),
          child: SlideTransition(
            position: Tween(begin: const Offset(0, .05), end: Offset.zero).animate(c),
            child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(c), child: child),
          ),
        );
      },
    ),
  );
}

/// Staggered entrance for lists and sections.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.index = 0, this.from = const Offset(0, 26)});
  final Widget child;
  final int index;
  final Offset from;
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final int _delay = min(widget.index, 8) * 60;
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: 460 + _delay))..forward();
  late final _a = CurvedAnimation(parent: _c, curve: Interval(_delay / (460 + _delay), 1, curve: DJ.sheetCurve));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (calm(context)) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value.clamp(0, 1),
        child: Transform.translate(
          offset: widget.from * (1 - _a.value),
          child: Transform.scale(scale: .97 + .03 * _a.value, child: child),
        ),
      ),
      child: widget.child,
    );
  }
}

/// A number that rolls up or down to its new value.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.format, required this.style});
  final double value;
  final String Function(double) format;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: Duration(milliseconds: calm(context) ? 0 : 900),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(format(v), maxLines: 1, style: style)),
  );
}

/// Text (or any widget) that rolls vertically when its key changes.
class Roll extends StatelessWidget {
  const Roll({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 320),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
    transitionBuilder: (c, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a), child: c),
    ),
    child: child,
  );
}

/// A tick that draws itself inside a blooming circle, with a burst of confetti.
class SuccessMark extends StatefulWidget {
  const SuccessMark({super.key, this.size = 108, this.confetti = true});
  final double size;
  final bool confetti;
  @override
  State<SuccessMark> createState() => _SuccessMarkState();
}

class _SuccessMarkState extends State<SuccessMark> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Done',
    child: SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(painter: _SuccessPainter(calm(context) ? 1 : _c.value, widget.confetti && !calm(context), DJ.teal)),
      ),
    ),
  );
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t, this.confetti, this.color);
  final double t;
  final bool confetti;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width * .36;
    double seg(double a, double b, Curve k) => k.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
    if (confetti) {
      final p = seg(.18, 1, Curves.easeOutCubic);
      final rnd = Random(7);
      const tones = [DJ.gold, DJ.brandTeal, Color(0xFF0E9F6E), Color(0xFFE5674E)];
      for (var i = 0; i < 26; i++) {
        final ang = i / 26 * 2 * pi + rnd.nextDouble() * .3;
        final dist = r * (1 + p * (1.1 + rnd.nextDouble() * 1.5));
        final pos = c + Offset(cos(ang) * dist, sin(ang) * dist + p * p * 26);
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(ang + p * 6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 8, height: 4), const Radius.circular(2)),
          Paint()..color = tones[i % tones.length].withValues(alpha: p == 0 ? 0 : (1 - p)),
        );
        canvas.restore();
      }
    }
    final bloom = seg(0, .4, Curves.easeOutBack);
    canvas.drawCircle(c, r * 1.28 * bloom, Paint()..color = color.withValues(alpha: .16));
    canvas.drawCircle(c, r * bloom, Paint()..color = color);
    final tick = seg(.28, .62, Curves.easeOutCubic);
    if (tick > 0) {
      final path = Path()
        ..moveTo(c.dx - r * .42, c.dy + r * .02)
        ..lineTo(c.dx - r * .1, c.dy + r * .34)
        ..lineTo(c.dx + r * .46, c.dy - r * .3);
      final m = path.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * tick),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .17
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter o) => o.t != t;
}

/// Segmented control with a thumb that springs between choices.
class SlideTabs extends StatelessWidget {
  const SlideTabs({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    height: 48,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(16)),
    child: Stack(
      children: [
        AnimatedAlign(
          duration: Duration(milliseconds: calm(context) ? 0 : 340),
          curve: Curves.easeOutBack,
          alignment: Alignment(labels.length == 1 ? 0 : -1 + 2 * index / (labels.length - 1), 0),
          child: FractionallySizedBox(
            widthFactor: 1 / labels.length,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(12), boxShadow: DJ.lift()),
            ),
          ),
        ),
        Row(
          children: [
            for (final (i, l) in labels.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: dj(13.5, weight: i == index ? 750 : 600, color: i == index ? DJ.navy : DJ.mute),
                        child: Text(l, maxLines: 1),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
