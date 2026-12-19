import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Sun / moon switch: a little pill whose knob slides across while the
/// icon spins from sun to moon. Light is the default.
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ThemeStore>();
    final dark = store.isDark(context);
    const d = Duration(milliseconds: 380);
    return Semantics(
      button: true,
      toggled: dark,
      label: dark ? 'Dark mode on. Switch to light' : 'Light mode on. Switch to dark',
      child: Tap(
        onTap: () => store.toggle(context),
        child: AnimatedContainer(
          duration: d,
          curve: Curves.easeOutCubic,
          width: 64,
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF26262B) : const Color(0xFFE7E9EC),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: dark ? const Color(0xFF3A3A40) : const Color(0xFFD9DCE0)),
          ),
          child: AnimatedAlign(
            duration: d,
            curve: Curves.easeOutBack,
            alignment: dark ? Alignment.centerRight : Alignment.centerLeft,
            child: AnimatedContainer(
              duration: d,
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark ? const Color(0xFF111113) : Colors.white,
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
              ),
              child: AnimatedSwitcher(
                duration: d,
                transitionBuilder: (c, a) => RotationTransition(
                  turns: Tween(begin: .6, end: 1.0).animate(a),
                  child: ScaleTransition(scale: a, child: c),
                ),
                child: Icon(
                  dark ? Symbols.dark_mode_rounded : Symbols.light_mode_rounded,
                  key: ValueKey(dark),
                  size: 17,
                  fill: 1,
                  color: dark ? DJ.gold : const Color(0xFFE3A72F),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
