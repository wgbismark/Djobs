import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// A monthly plan to choose. Used by shops and artisans.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.title, required this.fee, required this.benefits, required this.selected, this.onTap, this.footer});
  final String title;
  final int fee;
  final List<String> benefits;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? DJ.tealSoft : DJ.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: selected ? DJ.teal : DJ.line, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: dj(18, weight: 800))),
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutBack,
                  child: Icon(Symbols.check_circle_rounded, fill: 1, color: DJ.teal, size: 26),
                ),
              ],
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '₵$fee', style: djDisplay(30, color: DJ.navy)),
                  TextSpan(text: ' a month', style: dj(14, color: DJ.mute)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final b in benefits)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Symbols.check_rounded, size: 18, color: DJ.teal, weight: 700),
                    const SizedBox(width: 8),
                    Expanded(child: Text(b, style: dj(14, height: 1.35))),
                  ],
                ),
              ),
            if (footer != null) ...[const SizedBox(height: 16), footer!],
          ],
        ),
      ),
    ),
  );
}
