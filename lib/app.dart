import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/widgets/responsive.dart';
import 'package:djobs/artisan/app.dart';
import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/terms_gate.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/particles.dart';
import 'package:djobs/core/update/update_gate.dart';
import 'package:djobs/core/widgets/theme_switch.dart';
import 'package:djobs/customer/app.dart';
import 'package:djobs/shop/app.dart';

/// One app, three sides: customer, artisan and shop, with a chooser in front.
class DjobsApp extends StatelessWidget {
  const DjobsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.watch<RoleStore>().role;
    final account = context.watch<AccountStore>();
    final Widget side = switch (role) {
      null => const _ChooserApp(),
      AppRole.customer => const DjobsCustomerApp(),
      AppRole.artisan => const ArtisanApp(),
      AppRole.shop => const ShopApp(),
    };
    final termsRole = switch (role) {
      AppRole.customer => 'customer',
      AppRole.artisan => 'artisan',
      _ => null,
    };
    final dark = context.watch<ThemeStore>().isDark(context);
    final Widget app = account.user == null || termsRole == null
        ? side
        : MaterialApp(
            title: 'D-JOBS',
            debugShowCheckedModeBanner: false,
            theme: (() {
              DJ.setDark(dark);
              return buildTheme();
            })(),
            builder: (context, child) => ResponsiveFrame(child: child!),
            home: TermsGate(role: termsRole, child: side),
          );
    return UpdateGate(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 520),
          switchInCurve: DJ.sheetCurve,
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween(begin: 1.06, end: 1.0).animate(a),
              child: c,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(role), child: app),
        ),
      ),
    );
  }
}

class _ChooserApp extends StatefulWidget {
  const _ChooserApp();
  @override
  State<_ChooserApp> createState() => _ChooserAppState();
}

class _ChooserAppState extends State<_ChooserApp> {
  @override
  Widget build(BuildContext context) {
    // Follows the light/dark switch live (light by default).
    final dark = context.watch<ThemeStore>().isDark(context);
    DJ.setDark(dark);
    return MaterialApp(
      key: ValueKey(dark),
      title: 'D-JOBS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      builder: (context, child) => ResponsiveFrame(child: child!),
      home: const RoleChooserScreen(),
    );
  }
}

/// "Who are you?" The first screen of the app.
class RoleChooserScreen extends StatefulWidget {
  const RoleChooserScreen({super.key});
  @override
  State<RoleChooserScreen> createState() => _RoleChooserScreenState();
}

class _RoleChooserScreenState extends State<RoleChooserScreen>
    with SingleTickerProviderStateMixin {
  AppRole? _picked;

  /// Slowly turns the light around each card's border.
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  static final _roles = [
    (
      AppRole.customer,
      Img.welcomeHero,
      const Alignment(0, -.15),
      Symbols.home_repair_service_rounded,
      'I need a job done',
      'Get estimates from ID-checked artisans',
    ),
    (
      AppRole.artisan,
      Img.person('kwame'),
      const Alignment(0, -.7),
      Symbols.engineering_rounded,
      'I’m an artisan',
      'Find work nearby. Paid to MoMo.',
    ),
    (
      AppRole.shop,
      Img.category('plumbing'),
      Alignment.center,
      Symbols.storefront_rounded,
      'I own a shop',
      'Sell materials to verified artisans',
    ),
  ];

  /// The picked card grows while the others bow out, then that side opens.
  Future<void> _pick(AppRole r) async {
    if (_picked != null) return;
    final store = context.read<RoleStore>();
    if (!calm(context)) {
      setState(() => _picked = r);
      await Future<void>.delayed(const Duration(milliseconds: 420));
    }
    store.set(r);
  }

  Widget _tile(int i) {
    final r = _roles[i];
    return Reveal(
      index: i + 2,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: _picked == null || _picked == r.$1 ? 1 : 0,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 420),
          curve: DJ.sheetCurve,
          scale: _picked == r.$1 ? 1.05 : (_picked == null ? 1 : .92),
          child: _RoleCard(
            index: i,
            image: r.$2,
            align: r.$3,
            icon: r.$4,
            title: r.$5,
            body: r.$6,
            onTap: () => _pick(r.$1),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final dark = DJ.isDark;
    final head = dark ? DJ.cream : DJ.navy;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: dark ? DJ.ink : DJ.paper,
        body: Stack(
          children: [
            Positioned(
              top: -120,
              right: -80,
              child: _Glow(
                color: DJ.gold.withValues(alpha: dark ? .2 : .16),
                size: 340,
              ),
            ),
            Positioned(
              bottom: -60,
              left: -140,
              child: _Glow(
                color: DJ.brandTeal.withValues(alpha: dark ? .4 : .12),
                size: 420,
              ),
            ),
            const Positioned.fill(child: FloatingParticles()),

            LayoutBuilder(
              builder: (context, box) {
                // Share the space left under the heading between three cards.
                // Bigger text needs taller cards.

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    22,
                    pad.top + 22,
                    22,
                    pad.bottom + 22,
                  ),
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 260),
                      opacity: _picked == null ? 1 : 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              DjLogo(size: 34, dark: dark),
                              const Spacer(),
                              const ThemeSwitch(),
                            ],
                          ),
                          const SizedBox(height: 34),
                          Reveal(
                            child: Text(
                              'What brings\nyou here?',
                              style: djDisplay(42, color: head, height: 1.02),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Reveal(
                            index: 1,
                            child: Text(
                              'You can switch any time.',
                              style: dj(
                                16,
                                color: head.withValues(alpha: dark ? .75 : .6),
                              ),
                            ),
                          ),
                          const SizedBox(height: 26),
                        ],
                      ),
                    ),
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _tile(i),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A clean, Apple-style choice: a white card with continuous (squircle) corners,
/// a round colour icon, a title, one line and a chevron.
class _RoleCard extends StatefulWidget {
  const _RoleCard({
    required this.index,
    required this.image,
    required this.align,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });
  final int index;
  final String image;
  final Alignment align;
  final IconData icon;
  final String title, body;
  final VoidCallback onTap;

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _down = false;

  // D-JOBS blue, logo gold, and a lighter ocean blue.
  static const _tones = [
    [Color(0xFF1B6A93), Color(0xFF0E3242)],
    [Color(0xFFF2C14E), Color(0xFFD99A1E)],
    [Color(0xFF3A93C4), Color(0xFF1B6A93)],
  ];

  @override
  Widget build(BuildContext context) {
    final w = widget, dark = DJ.isDark;
    final tone = _tones[w.index % 3];
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(26),
      side: dark
          ? BorderSide(color: Colors.white.withValues(alpha: .07))
          : BorderSide.none,
    );
    return Semantics(
      button: true,
      label: '${w.title}. ${w.body}',
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.selectionClick();
          w.onTap();
        },
        child: AnimatedScale(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          scale: _down ? .97 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 138,
            clipBehavior: Clip.antiAlias,
            decoration: ShapeDecoration(
              color: dark
                  ? (_down ? const Color(0xFF222226) : const Color(0xFF1C1C1E))
                  : (_down ? const Color(0xFFF7F7F9) : Colors.white),
              shape: shape,
              shadows: dark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x0F0E3242),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                      BoxShadow(
                        color: Color(0x140E3242),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                        spreadRadius: -8,
                      ),
                    ],
            ),
            child: Stack(
              children: [
                // The photo fills the right side and melts into the card.
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 200,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => const LinearGradient(
                      colors: [Colors.transparent, Colors.black],
                      stops: [0, .62],
                    ).createShader(r),
                    child: SmartImage(
                      w.image,
                      alignment: w.align,
                      fallback: const ColoredBox(color: DJ.brandTeal),
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  top: 0,
                  bottom: 0,
                  right: 112,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: ShapeDecoration(
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: tone,
                          ),
                        ),
                        child: Icon(
                          w.icon,
                          size: 20,
                          fill: 1,
                          color: w.index == 1 ? DJ.brandNavy : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 9),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          w.title,
                          style: dj(
                            18,
                            weight: 800,
                            color: dark
                                ? const Color(0xFFF5F5F7)
                                : const Color(0xFF111113),
                            spacing: -.01,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        w.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: dj(
                          13,
                          color: dark
                              ? const Color(0xFFB0B0B6)
                              : const Color(0xFF6E6E73),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: .92),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Symbols.chevron_right_rounded,
                      size: 22,
                      color: DJ.brandNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}
