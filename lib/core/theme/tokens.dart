import 'package:flutter/material.dart';

/// One set of semantic colours (light or dark).
class DjPalette {
  const DjPalette({
    required this.navy,
    required this.paper,
    required this.white,
    required this.sand,
    required this.line,
    required this.mute,
    required this.faint,
    required this.teal,
    required this.tealSoft,
    required this.goldSoft,
    required this.goldInk,
    required this.goldDeep,
    required this.red,
    required this.redSoft,
  });
  final Color navy, paper, white, sand, line, mute, faint, teal, tealSoft, goldSoft, goldInk, goldDeep, red, redSoft;

  /// "Clean Light": white + whisper grey, near-black text, emerald-teal accent.
  static const light = DjPalette(
    navy: Color(0xFF111113), // primary text
    paper: Color(0xFFF6F7F8), // app background
    white: Color(0xFFFFFFFF), // cards
    sand: Color(0xFFF0F1F3), // secondary surfaces / wells
    line: Color(0xFFE8E8EB), // hairlines
    mute: Color(0xFF6B6B73), // secondary text
    faint: Color(0xFFA1A1AA), // tertiary text / placeholders
    teal: Color(0xFF14557A), // accent: D-JOBS blue (from the logo)
    tealSoft: Color(0xFFE7F0F6),
    goldSoft: Color(0xFFFDF4E1),
    goldInk: Color(0xFF8A5A00),
    goldDeep: Color(0xFFB7791F),
    red: Color(0xFFD93025),
    redSoft: Color(0xFFFDECEA),
  );

  /// Dark: true graphite, soft white text, brighter emerald.
  static const dark = DjPalette(
    navy: Color(0xFFF5F5F7),
    paper: Color(0xFF0A0A0B),
    white: Color(0xFF161618),
    sand: Color(0xFF1F1F22),
    line: Color(0xFF26262A),
    mute: Color(0xFFA1A1AA),
    faint: Color(0xFF71717A),
    teal: Color(0xFF3A93C4),
    tealSoft: Color(0xFF0F2633),
    goldSoft: Color(0xFF2E2410),
    goldInk: Color(0xFFF5C76A),
    goldDeep: Color(0xFFF0B84A),
    red: Color(0xFFF87171),
    redSoft: Color(0xFF2F1414),
  );
}

/// D-JOBS design tokens (README "Design tokens").
/// Semantic colours follow the current mode; `brand*`, `cream`, `ink` and `gold` never change.
class DJ {
  DJ._();

  static DjPalette _p = DjPalette.light;
  static bool get isDark => identical(_p, DjPalette.dark);
  static void setDark(bool dark) => _p = dark ? DjPalette.dark : DjPalette.light;

  // Fixed brand colours (surfaces that are always navy, text on them).
  static const brandNavy = Color(0xFF0E3242);
  static const brandTeal = Color(0xFF1B6A93);
  static const cream = Color(0xFFF6F3EC);
  static const ink = Color(0xFF0A2430);
  static const gold = Color(0xFFE3A72F);

  // Semantic colours (switch with light/dark).
  static Color get navy => _p.navy;
  static Color get paper => _p.paper;
  static Color get white => _p.white;
  static Color get sand => _p.sand;
  static Color get line => _p.line;
  static Color get mute => _p.mute;
  static Color get faint => _p.faint;
  static Color get teal => _p.teal;
  static Color get tealSoft => _p.tealSoft;
  static Color get goldSoft => _p.goldSoft;
  static Color get goldInk => _p.goldInk;
  static Color get goldDeep => _p.goldDeep;
  static Color get red => _p.red;
  static Color get redSoft => _p.redSoft;

  /// iOS-style interactive accent (buttons, links, selection).
  static Color get accent => teal;
  static Color get accentSoft => tealSoft;

  /// iOS system tints for status capsules.
  static Color get orange => isDark ? const Color(0xFFFF9F0A) : const Color(0xFFC25E00);
  static Color get orangeSoft => isDark ? const Color(0xFF3A2610) : const Color(0xFFFFF0E0);
  static Color get green => isDark ? const Color(0xFF30D158) : const Color(0xFF1E8E3E);
  static Color get greenSoft => isDark ? const Color(0xFF0F3019) : const Color(0xFFE5F6EA);

  // Radii
  static const rCard = 24.0;
  static const rInput = 16.0;
  static const rButton = 14.0;
  static const rSheet = 26.0;

  // Motion
  static const sheetCurve = Cubic(.2, .8, .2, 1);

  static const fontFamily = 'PlusJakartaSans';
  static const brandFont = 'Archivo'; // wordmark only
  static const monoFamily = 'JetBrainsMono';

  /// Hairline card shadow: `0 0 0 1px line`.
  static List<BoxShadow> hairline([Color? c, double w = 1]) => [BoxShadow(color: c ?? line, spreadRadius: w, blurRadius: 0)];

  /// Card elevation: hairline edge + one soft, low shadow (slim, not puffy).
  static List<BoxShadow> lift() => isDark
      ? [BoxShadow(color: line, spreadRadius: 1), const BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -10)]
      : [
          BoxShadow(color: line, spreadRadius: .6),
          const BoxShadow(color: Color(0x0F101828), blurRadius: 3, offset: Offset(0, 1)),
          const BoxShadow(color: Color(0x14101828), blurRadius: 28, offset: Offset(0, 12), spreadRadius: -12),
        ];

  /// Small elevation for chips and round buttons.
  static List<BoxShadow> liftSm() => isDark
      ? [BoxShadow(color: line, spreadRadius: 1)]
      : [BoxShadow(color: line, spreadRadius: .6), const BoxShadow(color: Color(0x0F101828), blurRadius: 6, offset: Offset(0, 2))];

  /// Flat inset field for inputs and value wells.
  static BoxDecoration well({double radius = 16}) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: sand,
    border: Border.all(color: line),
  );

  /// Graphite gradient for hero cards/headers (replaces heavy navy).
  static const heroGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E3242), Color(0xFF15506C)]);
  static const heroA = Color(0xFF0E3242);
  static const heroB = Color(0xFF15506C);

  static const floating = [BoxShadow(color: Color(0x33101828), offset: Offset(0, 14), blurRadius: 30, spreadRadius: -12)];
}

/// Text helper (Plus Jakarta Sans, variable weight 200–800).
/// Weights above 800 are capped; slight negative tracking on large sizes.
TextStyle dj(
  double size, {
  double weight = 500,
  double width = 100,
  Color? color,
  double? height,
  double? spacing,
  bool tabular = false,
  TextDecoration? decoration,
  String? family,
}) {
  final w = family == null ? weight.clamp(200, 800).toDouble() : weight;
  return TextStyle(
    fontFamily: family ?? DJ.fontFamily,
    fontSize: size,
    fontWeight: _nearest(w),
    fontVariations: [FontVariation('wght', w), if (family != null) FontVariation('wdth', width)],
    color: color,
    height: height,
    letterSpacing: spacing != null ? spacing * size : (size >= 20 ? -0.02 * size : (size >= 15 ? -0.006 * size : null)),
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    decoration: decoration,
    decorationColor: color,
  );
}

/// Display headline: extra-bold, tight tracking.
TextStyle djDisplay(double size, {Color? color, double weight = 800, double width = 106, double height = 1.08}) =>
    dj(size, weight: weight, width: width, color: color, height: height, spacing: -0.035);

TextStyle djMono(double size, {Color? color, double weight = 500, double? spacing}) => TextStyle(
  fontFamily: DJ.monoFamily,
  fontSize: size,
  fontVariations: [FontVariation('wght', weight)],
  color: color,
  letterSpacing: spacing == null ? null : spacing * size,
);

FontWeight _nearest(double w) {
  final i = ((w / 100).round()).clamp(1, 9);
  return FontWeight.values[i - 1];
}
