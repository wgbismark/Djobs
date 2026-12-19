import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';

class HeroSlide {
  final String image, eyebrow, title, sub, cta, category;
  final Alignment focus;
  const HeroSlide(this.image, this.eyebrow, this.title, this.sub, this.cta, this.category, {this.focus = Alignment.center});
}

final heroSlides = [
  HeroSlide(Img.category('plumbing'), 'PLUMBING · FROM ₵150', 'Leaks fixed\ntoday.', 'Verified plumbers, ready today', 'Book a plumber', 'plumbing'),
  HeroSlide(
    Img.welcomeHero,
    'HANDYMAN · NVTI CERTIFIED',
    'Fix it. Build it.\nHang it.',
    'Doors, shelves, furniture and more',
    'Book a handyman',
    'handyman',
    focus: const Alignment(0, -.4),
  ),
  HeroSlide(
    Img.category('electrical'),
    'ELECTRICAL · SAME DAY',
    'Power back on,\nsafely.',
    'Sockets, wiring, AC and solar',
    'Book an electrician',
    'electrical',
  ),
  HeroSlide(
    Img.category('cleaning'),
    'CLEANING · FROM ₵180',
    'Spotless home,\nzero stress.',
    'Deep cleans, move-in, after parties',
    'Book a cleaner',
    'cleaning',
    focus: const Alignment(0, -.3),
  ),
];

/// Immersive auto-playing photo hero for Home.
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({
    super.key,
    required this.greeting,
    required this.area,
    required this.unread,
    required this.onBook,
    required this.onBell,
    required this.search,
  });
  final String greeting, area;
  final bool unread;
  final ValueChanged<String> onBook;
  final VoidCallback onBell;
  final Widget search;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  final _pc = PageController();
  int _page = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pc.hasClients) return;
      final next = (_page + 1) % heroSlides.length;
      _pc.animateToPage(next, duration: const Duration(milliseconds: 700), curve: Curves.easeInOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final h = (MediaQuery.sizeOf(context).height * .6).clamp(440.0, 560.0);
    final s = heroSlides[_page];

    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
          child: SizedBox(
            height: h,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  onPointerDown: (_) => _timer?.cancel(),
                  onPointerUp: (_) => _start(),
                  child: PageView.builder(
                    controller: _pc,
                    itemCount: heroSlides.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => _KenBurns(key: ValueKey('kb$i$_page'), active: i == _page, slide: heroSlides[i]),
                  ),
                ),
                // Legibility: dark at top (status bar) and heavy navy at the bottom.
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [const Color(0x8C000000), const Color(0x00000000), DJ.heroA.withValues(alpha: .45), DJ.heroA.withValues(alpha: .95)],
                        stops: const [0, .3, .62, 1],
                      ),
                    ),
                  ),
                ),
                // Top glass controls.
                Positioned(
                  left: 16,
                  right: 16,
                  top: top + 8,
                  child: Row(
                    children: [
                      Flexible(
                        flex: 5,
                        child: _Glass(
                          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.location_on_rounded, size: 17, fill: 1, color: DJ.gold),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  widget.area,
                                  overflow: TextOverflow.ellipsis,
                                  style: dj(13, weight: 700, color: Colors.white),
                                ),
                              ),
                              Icon(Symbols.expand_more_rounded, size: 17, color: Colors.white.withValues(alpha: .8)),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      const _ThemeToggle(),
                      const SizedBox(width: 8),
                      Tap(
                        onTap: widget.onBell,
                        child: _Glass(
                          round: true,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(Symbols.notifications_rounded, size: 21, color: Colors.white),
                              if (widget.unread)
                                Positioned(
                                  right: -1,
                                  top: -1,
                                  child: Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: DJ.gold,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: DJ.ink, width: 1.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Slide copy.
                Positioned(
                  left: 22,
                  right: 22,
                  bottom: 52,
                  child: IgnorePointer(
                    ignoring: false,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 450),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(a),
                          child: c,
                        ),
                      ),
                      child: Column(
                        key: ValueKey(_page),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.greeting, style: dj(14, weight: 650, color: Colors.white.withValues(alpha: .85))),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(6)),
                            child: Text(s.eyebrow, style: dj(10.5, weight: 850, color: DJ.ink, spacing: .1)),
                          ),
                          const SizedBox(height: 10),
                          Text(s.title, style: djDisplay(38, color: Colors.white, weight: 870, width: 108, height: 1.0)),
                          const SizedBox(height: 8),
                          Text(s.sub, style: dj(14.5, color: Colors.white.withValues(alpha: .82))),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Tap(
                                onTap: () => widget.onBook(s.category),
                                child: Container(
                                  height: 46,
                                  padding: const EdgeInsets.symmetric(horizontal: 18),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(23)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(s.cta, style: dj(14.5, weight: 800, color: DJ.heroA)),
                                      const SizedBox(width: 8),
                                      Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(color: DJ.gold, shape: BoxShape.circle),
                                        child: Icon(Symbols.arrow_forward_rounded, size: 16, color: DJ.ink),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  for (var i = 0; i < heroSlides.length; i++)
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 300),
                                      margin: const EdgeInsets.only(left: 5),
                                      width: i == _page ? 22 : 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: i == _page ? DJ.gold : Colors.white.withValues(alpha: .45),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(left: 20, right: 20, bottom: -28, child: widget.search),
      ],
    );
  }
}

class _KenBurns extends StatelessWidget {
  const _KenBurns({super.key, required this.active, required this.slide});
  final bool active;
  final HeroSlide slide;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.0, end: active ? 1.12 : 1.0),
      duration: const Duration(seconds: 7),
      curve: Curves.easeOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, alignment: slide.focus, child: child),
      child: SmartImage(
        slide.image,
        alignment: slide.focus,
        fallback: Container(color: DJ.brandTeal),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.round = false, this.padding});
  final Widget child;
  final bool round;
  final EdgeInsets? padding;
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(round ? 22 : 20);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          width: round ? 44 : null,
          height: round ? 44 : null,
          alignment: round ? Alignment.center : null,
          padding: round ? null : padding,
          decoration: BoxDecoration(
            borderRadius: r,
            color: Colors.white.withValues(alpha: .16),
            border: Border.all(color: Colors.white.withValues(alpha: .28)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Sun/moon switch: spins and swaps icon when toggled.
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();
  @override
  Widget build(BuildContext context) {
    final dark = DJ.isDark;
    return Tap(
      onTap: () => context.read<ThemeStore>().toggle(context),
      child: _Glass(
        round: true,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          transitionBuilder: (c, a) => RotationTransition(
            turns: Tween(begin: .5, end: 1.0).animate(a),
            child: FadeTransition(opacity: a, child: c),
          ),
          child: Icon(
            dark ? Symbols.light_mode_rounded : Symbols.dark_mode_rounded,
            key: ValueKey(dark),
            size: 21,
            fill: 1,
            color: dark ? DJ.gold : Colors.white,
          ),
        ),
      ),
    );
  }
}
