import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:djobs/core/theme/tokens.dart';

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Home-D mark from the design handoff (do not redraw).
class DjMark extends StatelessWidget {
  DjMark({super.key, this.size = 40, Color? fg, this.accent = DJ.gold, this.opacity = 1}) : fg = fg ?? DJ.navy;
  final double size;
  final Color fg, accent;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final svg =
        '<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">'
        '<path fill-rule="evenodd" fill="${_hex(fg)}" fill-opacity="$opacity" d="M12 10 H50 A40 40 0 0 1 50 90 H12 Z M31 48 L50 29 L69 48 V72 H31 Z"/>'
        '<path d="M40.5 58 L47 64.5 L60 51.5" fill="none" stroke="${_hex(accent)}" stroke-opacity="$opacity" stroke-width="6.5" stroke-linecap="round" stroke-linejoin="round"/>'
        '</svg>';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

class DjWordmark extends StatelessWidget {
  DjWordmark({super.key, this.size = 22, Color? fg, this.accent = DJ.gold}) : fg = fg ?? DJ.navy;
  final double size;
  final Color fg, accent;

  @override
  Widget build(BuildContext context) {
    final s = dj(size, weight: 850, width: 112, color: fg, spacing: -0.02, height: 1, family: DJ.brandFont);
    return Text.rich(
      TextSpan(
        style: s,
        children: [
          TextSpan(text: 'D'),
          TextSpan(
            text: '–',
            style: s.copyWith(color: accent),
          ),
          TextSpan(text: 'JOBS'),
        ],
      ),
    );
  }
}

class DjLogo extends StatelessWidget {
  DjLogo({super.key, this.size = 36, this.dark = false});
  final double size;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    // "dark" means "sits on a dark background": always light ink, in either theme.
    final fg = dark ? DJ.cream : DJ.navy;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DjMark(size: size, fg: fg),
        SizedBox(width: size * .26),
        DjWordmark(size: size * .58, fg: fg),
      ],
    );
  }
}
