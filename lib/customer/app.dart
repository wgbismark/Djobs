import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/widgets/responsive.dart';
import 'package:djobs/core/auth/sides.dart';

import 'package:djobs/customer/screens/auth/welcome_screen.dart';
import 'package:djobs/customer/screens/onboarding/add_address_screen.dart';
import 'package:djobs/customer/screens/shell/home_shell.dart';
import 'package:djobs/customer/screens/shell/job_router.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/customer/widgets/toast.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class DjobsCustomerApp extends StatefulWidget {
  const DjobsCustomerApp({super.key});
  @override
  State<DjobsCustomerApp> createState() => _DjobsCustomerAppState();
}

class _DjobsCustomerAppState extends State<DjobsCustomerApp> with WidgetsBindingObserver {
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

  /// Switch palette, then rebuild every element so all colours refresh
  /// without losing the navigation stack or screen state.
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
      title: 'D-JOBS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeAnimationDuration: Duration.zero,
      navigatorKey: navigatorKey,
      builder: (context, child) => ResponsiveFrame(
        child: NoticeOverlay(
          onOpen: () {
            final nav = navigatorKey.currentState;
            final ctx = navigatorKey.currentContext;
            if (nav != null && ctx != null && ctx.read<JobStore>().job != null) {
              nav.popUntil((r) => r.isFirst);
              openCurrentJob(ctx);
            }
          },
          child: child!,
        ),
      ),
      home: const _Root(),
    );
  }
}

/// Picks the flow: signed out → welcome, no address → add address, else app.
class _Root extends StatelessWidget {
  const _Root();
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final Widget page = !auth.signedIn
        ? AutoEnter(enter: enterCustomer, child: WelcomeScreen())
        : auth.loadingAddress && auth.address == null
        ? const Scaffold(body: SizedBox())
        : auth.needsAddress
        ? AddAddressScreen(firstTime: true)
        : HomeShell();
    return AnimatedSwitcher(
      duration: Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
      child: KeyedSubtree(key: ValueKey(page.runtimeType), child: page),
    );
  }
}

/// On wide screens (web/desktop preview) keep a phone-width column.
