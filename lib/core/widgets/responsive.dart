import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:djobs/core/api/api_client.dart' show apiUrl;
import 'package:djobs/core/theme/tokens.dart';

/// Keeps every screen comfortable on any device:
/// - text follows the phone's size setting, but within 85–130%, so big fonts can't break layouts;
/// - on tablets, foldables and landscape the app shows as a centred column of phone width
///   (screens are designed for one hand), with the space around it calm and on-brand.
class ResponsiveFrame extends StatelessWidget {
  const ResponsiveFrame({super.key, required this.child});
  final Widget child;

  /// Widest the content gets.
  static const maxWidth = 480.0;

  /// Builds pointed at the staging server say so on every screen.
  static final staging = apiUrl.contains('staging');

  @override
  Widget build(BuildContext context) {
    final f = _frame(context);
    if (!staging) return f;
    return Banner(message: 'STAGING', location: BannerLocation.topEnd, color: const Color(0xFFD9822B), child: f);
  }

  Widget _frame(BuildContext context) {
    final mq = MediaQuery.of(context);
    final text = mq.textScaler.clamp(minScaleFactor: .85, maxScaleFactor: 1.3);
    final w = mq.size.width;
    if (w <= 560) return MediaQuery(data: mq.copyWith(textScaler: text), child: child);
    final width = math.min(maxWidth, w - 48);
    final tall = mq.size.height >= 700;
    final h = tall ? mq.size.height - 32 : mq.size.height;
    return ColoredBox(
      color: DJ.isDark ? const Color(0xFF050506) : const Color(0xFFE4E7EA),
      child: Center(
        child: Container(
          width: width,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tall ? 32 : 0),
            boxShadow: const [BoxShadow(color: Color(0x40101828), blurRadius: 60, offset: Offset(0, 24), spreadRadius: -20)],
          ),
          clipBehavior: Clip.antiAlias,
          child: MediaQuery(
            // The column is the whole "screen" for the layouts inside.
            data: mq.copyWith(textScaler: text, size: Size(width, h), padding: tall ? EdgeInsets.zero : mq.padding, viewPadding: tall ? EdgeInsets.zero : mq.viewPadding),
            child: ColoredBox(color: DJ.paper, child: child),
          ),
        ),
      ),
    );
  }
}
