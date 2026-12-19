import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/widgets/responsive.dart';
import 'package:djobs/core/auth/sides.dart';

import 'package:djobs/artisan/screens/auth/welcome_screen.dart';
import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';
import 'package:djobs/artisan/screens/onboarding/pending_home_screen.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';
import 'package:djobs/artisan/screens/shell.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/toast.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class ArtisanApp extends StatefulWidget {
  const ArtisanApp({super.key});
  @override
  State<ArtisanApp> createState() => _ArtisanAppState();
}

class _ArtisanAppState extends State<ArtisanApp> with WidgetsBindingObserver {
  ThemeStore? _theme;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.read<ThemeStore>();
    if (t != _theme) {
      _theme?.removeListener(_apply);
      _theme = t..addListener(_apply);
      DJ.setDark(t.isDark(context));
    }
  }

  @override
  void didChangePlatformBrightness() => _apply();

  void _apply() {
    final dark = _theme!.isDark(context);
    if (dark == DJ.isDark) return;
    DJ.setDark(dark);
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _theme?.removeListener(_apply);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'D-JOBS Artisan',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeAnimationDuration: Duration.zero,
      navigatorKey: navigatorKey,
      builder: (context, child) => ResponsiveFrame(
        child: NoticeOverlay(
          onOpen: () => navigatorKey.currentState?.popUntil((r) => r.isFirst),
          child: child!,
        ),
      ),
      home: const _Root(),
    );
  }
}

/// Signed out → welcome → profile → KYC → limited home → active app.
class _Root extends StatelessWidget {
  const _Root();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<SessionStore>();
    final Widget page = switch (s.me?.verification) {
      null => const AutoEnter(enter: enterArtisan, child: WelcomeScreen()),
      Verification.none => ProfileSetupScreen(),
      Verification.profileDone => KycScreen(),
      Verification.submitted => PendingArtisanHomeScreen(),
      Verification.verified => ArtisanShell(),
    };
    if (s.me == null) return page;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
      child: KeyedSubtree(key: ValueKey(page.runtimeType), child: page),
    );
  }
}
