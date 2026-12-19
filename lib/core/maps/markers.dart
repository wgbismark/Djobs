import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/theme/tokens.dart';

/// D-JOBS map pins, drawn on a canvas so they match the app rather than Google's defaults.
class Pins {
  Pins._();
  static final _cache = <String, BitmapDescriptor>{};

  static Future<BitmapDescriptor> _draw(String key, Size size, double dpr, void Function(Canvas c) paint) async {
    final k = '$key@$dpr/${DJ.isDark}';
    final hit = _cache[k];
    if (hit != null) return hit;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    paint(c);
    final img = await rec.endRecording().toImage((size.width * dpr).ceil(), (size.height * dpr).ceil());
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    return _cache[k] = BytesMapBitmap(bytes, imagePixelRatio: dpr);
  }

  static void _glyph(Canvas c, IconData icon, Offset centre, double size, Color color) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: color,
          fontVariations: const [FontVariation('FILL', 1), FontVariation('wght', 500)],
        ),
      ),
    )..layout();
    tp.paint(c, centre - Offset(tp.width / 2, tp.height / 2));
  }

  /// Teardrop pin with a house: the customer's address / the job site. Anchor (.5, 1).
  static Future<BitmapDescriptor> home(double dpr) => _draw('home', const Size(48, 60), dpr, (c) {
    const cx = 24.0, cy = 22.0, r = 19.0;
    final drop = Path()
      ..addOval(Rect.fromCircle(center: const Offset(cx, cy), radius: r))
      ..moveTo(cx - 11, cy + 15)
      ..quadraticBezierTo(cx, cy + 30, cx, cy + 34)
      ..quadraticBezierTo(cx, cy + 30, cx + 11, cy + 15)
      ..close();
    // soft ground shadow
    c.drawOval(Rect.fromCenter(center: const Offset(cx, 57), width: 16, height: 5), Paint()..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    c.drawPath(drop.shift(const Offset(0, 1.5)), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    c.drawPath(drop, Paint()..color = DJ.brandNavy);
    c.drawCircle(const Offset(cx, cy), r - 2.5, Paint()..color = DJ.gold);
    c.drawCircle(const Offset(cx, cy), r - 2.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x55FFFFFF));
    _glyph(c, Symbols.home_rounded, const Offset(cx, cy), 21, DJ.brandNavy);
  });

  /// Round photo badge with the gold "verified" ring: the artisan on the move. Anchor (.5, .5).
  static Future<BitmapDescriptor> person(String id, String initials, Color tone, double dpr) async {
    ui.Image? photo;
    try {
      final data = await rootBundle.load(Img.person(id));
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: (44 * dpr).round());
      photo = (await codec.getNextFrame()).image;
    } catch (_) {}
    return _draw('person:$id', const Size(60, 60), dpr, (c) {
      const o = Offset(30, 30);
      c.drawCircle(o + const Offset(0, 2), 26, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      c.drawCircle(o, 26, Paint()..color = const Color(0xFFE3A72F));
      c.drawCircle(o, 23.5, Paint()..color = const Color(0xFFFFFFFF));
      final clip = Rect.fromCircle(center: o, radius: 21);
      c.save();
      c.clipPath(Path()..addOval(clip));
      if (photo != null) {
        final src = photo.width / photo.height;
        final w = src >= 1 ? photo.height.toDouble() * 1 : photo.width.toDouble();
        final srcRect = Rect.fromLTWH((photo.width - w) / 2, 0, w, w);
        c.drawImageRect(photo, srcRect, clip, Paint()..filterQuality = FilterQuality.high);
      } else {
        c.drawRect(clip, Paint()..color = tone);
        final tp = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: initials,
            style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF)),
          ),
        )..layout();
        tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
      }
      c.restore();
    });
  }

  /// Where the artisan set off from. Anchor (.5, .5).
  static Future<BitmapDescriptor> start(double dpr) => _draw('start', const Size(22, 22), dpr, (c) {
    const o = Offset(11, 11);
    c.drawCircle(o, 8, Paint()..color = const Color(0xFFFFFFFF));
    c.drawCircle(o, 8, Paint()..style = PaintingStyle.stroke..strokeWidth = 3.5..color = DJ.brandNavy);
  });

  /// A small heading arrow (unused by default, handy for navigation views).
  static double bearing(LatLng a, LatLng b) {
    final lat1 = a.latitude * math.pi / 180, lat2 = b.latitude * math.pi / 180;
    final dl = (b.longitude - a.longitude) * math.pi / 180;
    final y = math.sin(dl) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dl);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }
}
