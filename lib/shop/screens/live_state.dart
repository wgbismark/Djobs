import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/state/shop_store.dart';

/// What a shop tab shows while its server data isn't there: loading, "currently not
/// available" (the server doesn't offer it yet) or an error with Try again.
class LiveStateView extends StatelessWidget {
  const LiveStateView({
    super.key,
    required this.state,
    required this.what,
    required this.onRetry,
    this.error,
  });

  final Live state;

  /// e.g. "Orders", "Earnings".
  final String what;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (state) {
      Live.idle || Live.loading => Column(
        key: const ValueKey('loading'),
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Shimmer(height: 96, radius: 22),
            ),
        ],
      ),
      Live.unavailable => _Message(
        key: const ValueKey('unavailable'),
        icon: Symbols.hourglass_empty_rounded,
        pill: 'Currently not available',
        title: '$what isn’t open yet',
        body: 'D-JOBS is still switching this on. It shows here as soon as it’s ready.',
        action: 'Check again',
        onTap: onRetry,
      ),
      Live.failed => _Message(
        key: const ValueKey('failed'),
        icon: Symbols.cloud_off_rounded,
        title: '$what could not load',
        body: error ?? 'Please try again.',
        action: 'Try again',
        onTap: onRetry,
        danger: true,
      ),
      Live.ready => const SizedBox.shrink(key: ValueKey('ready')),
    };
    return AnimatedSwitcher(
      duration: Duration(milliseconds: calm(context) ? 0 : 280),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
      child: child,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
    this.pill,
    this.danger = false,
  });

  final IconData icon;
  final String title, body, action;
  final String? pill;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
    child: Column(
      children: [
        PopIn(
          child: IconTile(
            icon,
            size: 76,
            radius: 26,
            bg: danger ? DJ.redSoft : DJ.goldSoft,
            fg: danger ? DJ.red : DJ.goldDeep,
          ),
        ),
        if (pill != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: DJ.goldSoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(pill!, style: dj(12, weight: 800, color: DJ.goldInk)),
          ),
        ],
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: dj(18, weight: 800)),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: dj(14.5, color: DJ.mute, height: 1.5),
        ),
        const SizedBox(height: 16),
        DjButton(
          action,
          icon: Symbols.refresh_rounded,
          variant: BtnVariant.secondary,
          expand: false,
          onPressed: onTap,
        ),
      ],
    ),
  );
}
