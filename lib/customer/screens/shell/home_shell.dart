import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/account/account_screen.dart';
import 'package:djobs/customer/screens/bookings/bookings_screen.dart';
import 'package:djobs/customer/screens/home/home_screen.dart';

class HomeShell extends StatefulWidget {
  HomeShell({super.key});
  static void goTab(BuildContext context, int i) => context.findAncestorStateOfType<_HomeShellState>()?.setTab(i);
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  void setTab(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final live = context.watch<JobStore>().job?.isLive ?? false;
    return Scaffold(
      extendBody: true,
      body: FadeIndexedStack(index: _tab, children: [HomeScreen(), BookingsScreen(), AccountScreen()]),
      bottomNavigationBar: GlassTabBar(
        active: _tab,
        badgeIndex: live ? 1 : null,
        onChanged: setTab,
        items: [(Symbols.home_rounded, 'Home'), (Symbols.calendar_month_rounded, 'Bookings'), (Symbols.account_circle_rounded, 'Account')],
      ),
    );
  }
}

/// Neumorphic floating tab bar: a soft raised slab in the background tone,
/// with the active tab sitting in a pressed-in well that slides between tabs.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({super.key, required this.items, required this.active, required this.onChanged, this.badgeIndex});
  final List<(IconData, String)> items;
  final int active;
  final int? badgeIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final dark = DJ.isDark;
    final base = dark ? const Color(0xFF1C1C1F) : const Color(0xFFF0F2F5);
    const height = 72.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, bottom + 12),
      child: Container(
        height: height,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: dark ? Colors.white.withValues(alpha: .05) : Colors.white.withValues(alpha: .9)),
          boxShadow: dark
              ? [
                  BoxShadow(color: Colors.white.withValues(alpha: .04), blurRadius: 14, offset: const Offset(-5, -5)),
                  BoxShadow(color: Colors.black.withValues(alpha: .7), blurRadius: 22, offset: const Offset(7, 9)),
                ]
              : const [
                  BoxShadow(color: Color(0xFFFFFFFF), blurRadius: 16, offset: Offset(-6, -6)),
                  BoxShadow(color: Color(0x40A3B1C6), blurRadius: 22, offset: Offset(8, 10)),
                ],
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / items.length;
            return Stack(
              children: [
                // Raised pill under the active tab.
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  left: w * active + 4,
                  width: w - 8,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: dark ? const Color(0xFF2A2A2F) : Colors.white,
                      boxShadow: dark
                          ? [BoxShadow(color: Colors.black.withValues(alpha: .55), blurRadius: 12, offset: const Offset(0, 5))]
                          : const [
                              BoxShadow(color: Color(0x1F101828), blurRadius: 14, offset: Offset(0, 6), spreadRadius: -2),
                              BoxShadow(color: Color(0x0D101828), blurRadius: 2, offset: Offset(0, 1)),
                            ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _NeuTab(icon: items[i].$1, label: items[i].$2, active: active == i, badge: badgeIndex == i, onTap: () => onChanged(i)),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NeuTab extends StatelessWidget {
  const _NeuTab({required this.icon, required this.label, required this.active, required this.badge, required this.onTap});
  final IconData icon;
  final String label;
  final bool active, badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? DJ.accent : DJ.mute;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedScale(
                scale: active ? 1.06 : 1,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: active ? 1 : 0),
                  duration: const Duration(milliseconds: 220),
                  builder: (_, f, _) => Icon(icon, size: 24, fill: f, weight: active ? 600 : 450, color: color),
                ),
              ),
              if (badge)
                Positioned(
                  top: -1,
                  right: -4,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: DJ.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: DJ.paper, width: 2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: dj(11, weight: active ? 750 : 550, color: color),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}
