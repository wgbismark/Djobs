import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Pieces of the terms screens. Every colour here reads well on the white and the dark theme.

/// The branded card at the top: always dark ink with cream text, in either theme.
class TermsHero extends StatelessWidget {
  const TermsHero({super.key, required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E3242), Color(0xFF0A2430)]),
      borderRadius: BorderRadius.circular(26),
      border: DJ.isDark ? Border.all(color: const Color(0xFF1F4656)) : null,
      boxShadow: DJ.isDark ? null : DJ.lift(),
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          right: -30,
          top: -40,
          child: Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [DJ.gold.withValues(alpha: .22), DJ.gold.withValues(alpha: 0)])),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: DJ.gold.withValues(alpha: .16), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: DJ.gold, size: 26, fill: 1),
            ),
            const SizedBox(height: 14),
            Text(title, style: dj(21, weight: 850, color: DJ.cream, height: 1.15)),
            const SizedBox(height: 6),
            Text(body, style: dj(14, color: DJ.cream.withValues(alpha: .78), height: 1.45)),
          ],
        ),
      ],
    ),
  );
}

/// The server names an icon per point ("shield", "money"…); map the common ones.
IconData termsIcon(String? name) => switch (name) {
  'shield' || 'safety' || 'verified' => Symbols.verified_user_rounded,
  'money' || 'payments' || 'escrow' || 'wallet' => Symbols.account_balance_wallet_rounded,
  'privacy' || 'lock' || 'data' => Symbols.lock_rounded,
  'id' || 'card' || 'badge' => Symbols.badge_rounded,
  'star' || 'rating' => Symbols.star_rounded,
  'phone' || 'sms' => Symbols.sms_rounded,
  'cancel' || 'refund' => Symbols.currency_exchange_rounded,
  'support' || 'help' || 'case' => Symbols.support_agent_rounded,
  'tax' => Symbols.receipt_long_rounded,
  _ => Symbols.check_circle_rounded,
};

/// One key point, numbered, with its icon in a soft tile.
class TermsPoint extends StatelessWidget {
  const TermsPoint({super.key, required this.n, required this.icon, required this.title, required this.text});
  final int n;
  final IconData icon;
  final String title, text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: DJ.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: DJ.line),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: DJ.teal, size: 21, fill: 1),
            ),
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: DJ.gold, shape: BoxShape.circle, border: Border.all(color: DJ.white, width: 2)),
                child: Text('$n', style: dj(9.5, weight: 900, color: const Color(0xFF111113))),
              ),
            ),
          ],
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: dj(14.5, weight: 750, color: DJ.navy, height: 1.3)),
              if (text.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(text, style: dj(13, color: DJ.mute, height: 1.5)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Language picker as chips. (No "translate" icon: it draws a Chinese character.)
class TermsLanguages extends StatelessWidget {
  const TermsLanguages({super.key, required this.languages, required this.value, required this.onChanged, this.loading = false});
  final List<String> languages;
  final String value;
  final ValueChanged<String> onChanged;
  final bool loading;

  /// Language names as people say them, when the server sends a code.
  static String label(String l) => switch (l.trim().toLowerCase()) {
    'en' || 'eng' || 'english' => 'English',
    'tw' || 'twi' || 'ak' || 'aka' || 'akan' => 'Twi',
    'ee' || 'ewe' => 'Ewe',
    'gaa' || 'ga' => 'Ga',
    'dag' || 'dagbani' => 'Dagbani',
    'ha' || 'hau' || 'hausa' => 'Hausa',
    'fat' || 'fante' || 'fanti' => 'Fante',
    'fr' || 'fra' || 'french' => 'French',
    _ => l.trim(),
  };

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final l in languages)
        DjChip(
          label(l),
          active: l == value,
          icon: l == value ? (loading ? Symbols.progress_activity_rounded : Symbols.check_rounded) : null,
          onTap: loading ? null : () => onChanged(l),
        ),
    ],
  );
}

/// An agreement line: the whole tile is the tap target; the box fills and ticks with a little pop.
class AgreeTile extends StatelessWidget {
  const AgreeTile({super.key, required this.label, required this.value, required this.onChanged, this.optional = false, this.icon});
  final String label;
  final bool value, optional;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final d = Duration(milliseconds: calm(context) ? 0 : 220);
    return Semantics(
      checked: value,
      label: label,
      child: Tap(
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: AnimatedContainer(
          duration: d,
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            color: value ? DJ.tealSoft : DJ.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: value ? DJ.teal : DJ.line, width: value ? 1.6 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: d,
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: value ? DJ.teal : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: value ? DJ.teal : DJ.faint, width: 2),
                ),
                child: AnimatedScale(
                  duration: d,
                  curve: Curves.easeOutBack,
                  scale: value ? 1 : 0,
                  child: Icon(Symbols.check_rounded, size: 17, weight: 700, color: DJ.isDark ? const Color(0xFF0A0A0B) : Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: dj(14, weight: value ? 650 : 500, color: DJ.navy, height: 1.4)),
                    if (optional) ...[
                      const SizedBox(height: 2),
                      Text('Optional', style: dj(11.5, weight: 650, color: DJ.mute)),
                    ],
                  ],
                ),
              ),
              if (icon != null) ...[const SizedBox(width: 8), Icon(icon, size: 19, color: value ? DJ.teal : DJ.faint)],
            ],
          ),
        ),
      ),
    );
  }
}
