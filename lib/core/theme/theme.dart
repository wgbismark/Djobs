import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:djobs/core/theme/tokens.dart';

ThemeData buildTheme() {
  final dark = DJ.isDark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: DJ.fontFamily,
    scaffoldBackgroundColor: DJ.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: DJ.brandNavy,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: DJ.navy,
      secondary: DJ.teal,
      tertiary: DJ.gold,
      surface: DJ.paper,
      error: DJ.red,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: DJ.navy, displayColor: DJ.navy),
    textSelectionTheme: TextSelectionThemeData(cursorColor: DJ.navy, selectionColor: DJ.goldSoft, selectionHandleColor: DJ.gold),
    appBarTheme: AppBarTheme(
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? DJ.teal : DJ.sand),
      trackOutlineColor: WidgetStatePropertyAll(Colors.transparent),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SmoothPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: SmoothPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: SmoothPageTransitionsBuilder(),
      },
    ),
  );
}

/// New pages fade and lift in.
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 440);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final inCurve = CurvedAnimation(parent: animation, curve: DJ.sheetCurve, reverseCurve: Curves.easeInCubic);
    final outCurve = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    // The page underneath sinks back as the new one rises over it.
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: .95).animate(outCurve),
      child: FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: const Interval(0, .55)),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .05), end: Offset.zero).animate(inCurve),
          child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(inCurve), child: child),
        ),
      ),
    );
  }
}
