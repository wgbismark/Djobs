import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/widgets/responsive.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/screens/apply.dart';
import 'package:djobs/shop/screens/auth.dart';
import 'package:djobs/shop/screens/review.dart';
import 'package:djobs/shop/screens/shell.dart';
import 'package:djobs/shop/state/shop_store.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class ShopApp extends StatefulWidget {
  const ShopApp({super.key});
  @override
  State<ShopApp> createState() => _ShopAppState();
}

class _ShopAppState extends State<ShopApp> with WidgetsBindingObserver {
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

  /// Switch palette, then rebuild every element so all colours refresh.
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'D-JOBS Shop',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    themeAnimationDuration: Duration.zero,
    navigatorKey: navigatorKey,
    builder: (context, child) => ResponsiveFrame(child: _Notices(child: child!)),
    home: const _Root(),
  );
}

/// Signed out → apply → being checked → selling.
class _Root extends StatelessWidget {
  const _Root();
  @override
  Widget build(BuildContext context) {
    final Widget page = switch (context.watch<ShopStore>().stage) {
      ShopStage.signedOut => const AutoEnter(enter: enterShop, child: ShopWelcome()),
      ShopStage.applying => const ApplyScreen(),
      ShopStage.submitted || ShopStage.checked => const ShopReviewScreen(),
      ShopStage.active => const ShopShell(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      switchInCurve: DJ.sheetCurve,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(a), child: c),
      ),
      child: KeyedSubtree(key: ValueKey(page.runtimeType), child: page),
    );
  }
}

/// Slide-down in-app notification.
class _Notices extends StatefulWidget {
  const _Notices({required this.child});
  final Widget child;
  @override
  State<_Notices> createState() => _NoticesState();
}

class _NoticesState extends State<_Notices> {
  late final ShopStore _store = context.read<ShopStore>();
  ShopNotice? _shown;
  bool _visible = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _store.notice.addListener(_on);
  }

  void _on() {
    final n = _store.notice.value;
    if (n == null || !mounted) return;
    _hide?.cancel();
    setState(() {
      _shown = n;
      _visible = true;
    });
    _hide = Timer(const Duration(milliseconds: 3800), _close);
  }

  void _close() {
    if (mounted) setState(() => _visible = false);
    _store.notice.value = null;
  }

  @override
  void dispose() {
    _hide?.cancel();
    _store.notice.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 8;
    return Stack(
      children: [
        widget.child,
        AnimatedPositioned(
          duration: const Duration(milliseconds: 480),
          curve: _visible ? Curves.easeOutBack : Curves.easeInCubic,
          left: 12,
          right: 12,
          top: _visible ? top : -150,
          child: Material(
            color: Colors.transparent,
            child: Tap(
              onTap: () {
                _close();
                navigatorKey.currentState?.popUntil((r) => r.isFirst);
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: DJ.ink, borderRadius: BorderRadius.circular(20), boxShadow: DJ.floating),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: DJ.cream, borderRadius: BorderRadius.circular(12)),
                      child: DjMark(size: 25, fg: DJ.brandNavy),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_shown?.title ?? '', style: dj(14, weight: 750, color: DJ.cream)),
                          Text(
                            _shown?.body ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: dj(12.5, color: DJ.cream.withValues(alpha: .78)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
