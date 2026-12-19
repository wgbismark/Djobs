import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';

/// Loads a local photo; if the file isn't there yet, shows [fallback].
class SmartImage extends StatelessWidget {
  SmartImage(this.path, {super.key, this.fit = BoxFit.cover, required this.fallback, this.alignment = Alignment.center});
  final String path;
  final BoxFit fit;
  final Widget fallback;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      path,
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => fallback,
      frameBuilder: (context, child, frame, sync) =>
          sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Duration(milliseconds: 350), child: child),
    );
  }
}

/// SVG illustration with a branded fallback (icon in a soft tile).
class Illo extends StatelessWidget {
  Illo(this.path, {super.key, this.height = 160, required this.icon, Color? tint, Color? iconColor})
    : tint = tint ?? DJ.goldSoft,
      iconColor = iconColor ?? DJ.goldDeep;
  final String path;
  final double height;
  final IconData icon;
  final Color tint, iconColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: SvgPicture.asset(
        path,
        height: height,
        errorBuilder: (_, _, _) => Center(
          child: Container(
            width: height * .62,
            height: height * .62,
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(height * .2)),
            child: Icon(icon, size: height * .3, color: iconColor, fill: 1),
          ),
        ),
      ),
    );
  }
}

/// Striped placeholder used in the prototype for photos/maps/documents.
class StripedBox extends StatelessWidget {
  StripedBox({super.key, this.label, this.radius = 14, this.dark = false, this.child});
  final String? label;
  final double radius;
  final bool dark;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        painter: _Stripes(dark ? Color(0xFF2A3A40) : DJ.sand, dark ? Color(0xFF33454C) : Color(0xFFE6DECB)),
        child: Center(
          child:
              child ??
              (label == null
                  ? null
                  : Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: DJ.paper, borderRadius: BorderRadius.circular(6)),
                      child: Text(label!, style: djMono(11, color: DJ.mute)),
                    )),
        ),
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  _Stripes(this.a, this.b);
  final Color a, b;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = a);
    final p = Paint()
      ..color = b
      ..strokeWidth = 8 / 1.414 * 1.4;
    for (double x = -size.height; x < size.width + size.height; x += 16 * 1.414) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Stripes old) => old.a != a || old.b != b;
}

/// Map placeholder (prototype MapBox) — swap for Google Maps / Mapbox SDK.
class MapBox extends StatelessWidget {
  MapBox({super.key, this.height = 150, this.children = const []});
  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _MapGrid())),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _MapGrid extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = (DJ.isDark ? const Color(0xFF15252C) : const Color(0xFFE8ECEE)));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-12 * 3.14159 / 180);
    canvas.scale(1.4);
    final road = Paint()
      ..color = (DJ.isDark ? const Color(0xFF1F323B) : Colors.white)
      ..strokeWidth = 3;
    final w = size.width, h = size.height;
    for (double x = -w; x < w; x += 46) {
      canvas.drawLine(Offset(x, -h), Offset(x, h), road);
    }
    for (double y = -h; y < h; y += 38) {
      canvas.drawLine(Offset(-w, y), Offset(w, y), road);
    }
    // a couple of main roads + green patch for character
    final main = Paint()
      ..color = (DJ.isDark ? const Color(0xFF2A4250) : Colors.white)
      ..strokeWidth = 7;
    canvas.drawLine(Offset(-w, -6), Offset(w, -6), main);
    canvas.drawLine(Offset(40, -h), Offset(40, h), main);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-150, 14, 70, 26), Radius.circular(6)),
      Paint()..color = (DJ.isDark ? const Color(0xFF1B3A2C) : const Color(0xFFD3E5CC)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PinIcon extends StatelessWidget {
  PinIcon({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Icon(Symbols.location_on_rounded, size: size, color: DJ.navy, fill: 1);
}
