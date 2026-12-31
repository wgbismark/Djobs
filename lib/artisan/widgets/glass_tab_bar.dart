import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';

/// The artisan's floating bottom bar: frosted glass, with a navy pill (gold icon,
/// white label) that slides under the active tab.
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
    const height = 70.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottom + 10),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(color: (dark ? Colors.black : const Color(0xFF0E3242)).withValues(alpha: dark ? .55 : .16), blurRadius: 30, offset: const Offset(0, 12)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: (dark ? const Color(0xFF16232B) : Colors.white).withValues(alpha: dark ? .86 : .88),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: dark ? Colors.white.withValues(alpha: .07) : const Color(0x140E3242)),
              ),
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth / items.length;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        duration: Duration(milliseconds: calm(context) ? 0 : 420),
                        curve: Curves.easeOutBack,
                        left: w * active + 3,
                        width: w - 6,
                        top: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(23),
                            gradient: DJ.heroGradient,
                            boxShadow: const [BoxShadow(color: Color(0x400E3242), blurRadius: 12, offset: Offset(0, 5))],
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < items.length; i++)
                            Expanded(
                              child: _Tab(icon: items[i].$1, label: items[i].$2, active: active == i, badge: badgeIndex == i, onTap: () => onChanged(i)),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.icon, required this.label, required this.active, required this.badge, required this.onTap});
  final IconData icon;
  final String label;
  final bool active, badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = active ? DJ.gold : DJ.mute;
    final textColor = active ? Colors.white : DJ.mute;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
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
                  scale: active ? 1.08 : 1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: active ? 1 : 0),
                    duration: const Duration(milliseconds: 240),
                    builder: (_, f, _) => Icon(icon, size: 23, fill: f, weight: active ? 600 : 450, color: Color.lerp(DJ.mute, iconColor, f)),
                  ),
                ),
                if (badge)
                  Positioned(
                    top: -2,
                    right: -5,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: DJ.red, shape: BoxShape.circle, border: Border.all(color: DJ.paper, width: 2)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: dj(10.5, weight: active ? 800 : 600, color: textColor),
              child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}
