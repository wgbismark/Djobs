import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/artisan/screens/earnings/real_earnings.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// The artisan's tax (API: GET /artisan/tax). Nothing is taken per job: the
/// quarter's tax and permit instalment come from the wallet when it ends.
class TaxScreen extends StatelessWidget {
  const TaxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.watch<AccountStore>().user != null) return const RealTaxScreen();
    final w = context.watch<WorkStore>();
    final (from, to) = w.quarter;
    final through = DateTime.now().difference(from).inHours / to.difference(from).inHours;
    final soft = DJ.cream.withValues(alpha: .75);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Tax and permit', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  Reveal(
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(gradient: DJ.heroGradient, borderRadius: BorderRadius.circular(28)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Building up this quarter', style: dj(15, weight: 600, color: soft)),
                          CountUp(w.taxDue, format: ghs, style: djDisplay(40, color: DJ.cream)),
                          const SizedBox(height: 18),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: through.clamp(0.0, 1.0)),
                              duration: const Duration(milliseconds: 1000),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, _) =>
                                  LinearProgressIndicator(value: v, minHeight: 7, color: DJ.gold, backgroundColor: DJ.cream.withValues(alpha: .14)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Taken from your wallet after ${DateFormat('d MMMM').format(to.subtract(const Duration(days: 1)))}. Nothing comes off each job.',
                            style: dj(13.5, color: soft, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Reveal(
                    index: 1,
                    child: DjCard(
                      child: Column(
                        children: [
                          MoneyRow('Earned this quarter', ghs(w.quarterTurnover)),
                          MoneyRow('GRA tax (3%)', ghs(w.mtsDue)),
                          MoneyRow('Assembly permit', w.permit == PermitState.accepted ? 'Already paid' : ghs(w.permitDue)),
                        ],
                      ),
                    ),
                  ),
                  SectionLabel('Make it easier'),
                  Reveal(
                    index: 2,
                    child: _Action(
                      icon: Symbols.badge_rounded,
                      title: w.tinLinked ? 'TIN linked' : 'Link your TIN',
                      sub: w.tinLinked ? 'Your Ghana Card PIN is your tax number.' : 'Use your Ghana Card PIN so GRA can credit your tax to you.',
                      done: w.tinLinked,
                      onTap: w.tinLinked ? null : () => _linkTin(context),
                    ),
                  ),
                  Reveal(
                    index: 3,
                    child: _Action(
                      icon: Symbols.workspace_premium_rounded,
                      title: switch (w.permit) {
                        PermitState.none => 'Already have a permit?',
                        PermitState.pending => 'Checking your permit',
                        PermitState.accepted => 'Permit accepted',
                      },
                      sub: w.permit == PermitState.none ? 'Send this year’s permit and we won’t charge you for one.' : 'We’ll text you when it changes.',
                      done: w.permit == PermitState.accepted,
                      busy: w.permit == PermitState.pending,
                      onTap: w.permit == PermitState.none
                          ? () {
                              HapticFeedback.mediumImpact();
                              w.sendPermit();
                            }
                          : null,
                    ),
                  ),
                  SectionLabel('Past quarters'),
                  DjCard(
                    child: Column(
                      children: [
                        MoneyRow('July to September 2026', ghs(192.6), strong: true),
                        MoneyRow('Sent to GRA', 'MTS-2026Q3-0418', muted: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _linkTin(BuildContext context) {
    final w = context.read<WorkStore>();
    showDjSheet(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Link your TIN', style: dj(20, weight: 800)),
          const SizedBox(height: 8),
          Text(
            'D-JOBS will ask GRA to confirm your Ghana Card PIN as your tax number, and use it to send your tax in your name.',
            style: dj(15, color: DJ.mute, height: 1.5),
          ),
          const SizedBox(height: 20),
          DjButton(
            'I agree, link it',
            onPressed: () {
              Navigator.pop(ctx);
              w.linkTin();
            },
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.title, required this.sub, this.done = false, this.busy = false, this.onTap});
  final IconData icon;
  final String title, sub;
  final bool done, busy;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => DjCard(
    margin: const EdgeInsets.only(bottom: 10),
    onTap: onTap,
    child: Row(
      children: [
        IconTile(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Roll(
                child: Text(title, key: ValueKey(title), style: dj(15.5, weight: 750)),
              ),
              Text(sub, style: dj(13, color: DJ.mute, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (busy)
          Spinner(size: 20, color: DJ.teal)
        else if (done)
          PopIn(child: Icon(Symbols.check_circle_rounded, fill: 1, color: DJ.teal))
        else
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
      ],
    ),
  );
}
