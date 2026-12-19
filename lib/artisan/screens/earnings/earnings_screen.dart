import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/rules.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/screens/earnings/tax_screen.dart';
import 'package:djobs/artisan/screens/earnings/real_earnings.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Signed in: the real wallet from the server, never sample payouts.
    if (context.watch<AccountStore>().user != null) return const RealEarningsScreen();
    final w = context.watch<WorkStore>();
    final top = MediaQuery.of(context).padding.top;
    final week = w.payouts.where((p) => DateTime.now().difference(p.at).inDays < 7).fold<double>(0, (s, p) => s + p.net);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, top + 16, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [DJ.heroA, DJ.heroB]),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Earnings', style: dj(17, weight: 750, color: DJ.cream)),
                const SizedBox(height: 18),
                Text('WALLET BALANCE', style: dj(11.5, weight: 800, color: DJ.gold, spacing: .1)),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: w.balance),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Text(ghs(v), style: djDisplay(40, color: DJ.cream, weight: 870)),
                ),
                const SizedBox(height: 4),
                Text('${ghs(week)} earned this week', style: dj(13.5, color: DJ.cream.withValues(alpha: .7))),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: DjButton(
                        'Withdraw to MoMo',
                        variant: BtnVariant.gold,
                        icon: Symbols.arrow_outward_rounded,
                        height: 48,
                        onPressed: () => _withdraw(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconBtn(Symbols.receipt_long_rounded, bg: DJ.cream.withValues(alpha: .1), color: DJ.cream, size: 48),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TaxCard(amount: w.taxDue),
                DjCard(
                  margin: const EdgeInsets.only(top: 10),
                  onTap: () => djPush(context, const PaymentSettingsScreen(artisan: true)),
                  child: Row(
                    children: [
                      IconTile(Symbols.account_balance_wallet_rounded, size: 44, bg: DJ.tealSoft, fg: DJ.teal),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Payout account', style: dj(15, weight: 750)),
                            Text('Choose where your earnings are sent', style: dj(12.5, color: DJ.mute)),
                          ],
                        ),
                      ),
                      Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                    ],
                  ),
                ),
                SectionLabel('Payouts'),
                for (final (i, p) in w.payouts.indexed)
                  Rise(
                    key: ValueKey('${p.jobId}${p.at}'),
                    index: i,
                    child: _PayoutTile(p: p),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _withdraw(BuildContext context) {
    final w = context.read<WorkStore>();
    final phone = context.read<SessionStore>().me!.phone;
    final amt = TextEditingController(text: w.balance.floor().toString());
    showDjSheet(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final a = double.tryParse(amt.text) ?? 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Withdraw to MoMo', style: dj(20, weight: 800)),
              const SizedBox(height: 6),
              Text('Available ${ghs(w.balance)} · sent to ${phone.isEmpty ? 'your MoMo' : phone}', style: dj(14, color: DJ.mute)),
              const SizedBox(height: 14),
              DjInput(
                controller: amt,
                keyboardType: TextInputType.number,
                prefixIcon: Symbols.payments_rounded,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 8),
              Text('Withdrawals above ₵2,000 are checked by our finance team first.', style: dj(12.5, color: DJ.mute)),
              const SizedBox(height: 16),
              DjButton(
                'Withdraw ${ghs(a)}',
                onPressed: a > 0 && a <= w.balance
                    ? () {
                        final r = w.withdraw(a);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(r == 'review' ? '${ghs(a)} is being reviewed by finance. You’ll get an SMS.' : '${ghs(a)} sent to your MoMo.'),
                          ),
                        );
                      }
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TaxCard extends StatelessWidget {
  const _TaxCard({required this.amount});
  final double amount;
  @override
  Widget build(BuildContext context) => DjCard(
    onTap: () => djPush(context, const TaxScreen()),
    child: Row(
      children: [
        IconTile(Symbols.account_balance_rounded, size: 46, bg: DJ.goldSoft, fg: DJ.goldDeep),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tax this quarter', style: dj(15.5, weight: 750)),
              Text('Taken once, at quarter end', style: dj(13, color: DJ.mute, height: 1.3)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(cedi(amount), style: dj(16, weight: 800, tabular: true)),
        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
      ],
    ),
  );
}

class _PayoutTile extends StatefulWidget {
  const _PayoutTile({required this.p});
  final Payout p;
  @override
  State<_PayoutTile> createState() => _PayoutTileState();
}

class _PayoutTileState extends State<_PayoutTile> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final callout = p.commission == 0;
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () => setState(() => _open = !_open),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(
                  callout ? Symbols.local_shipping_rounded : Symbols.task_alt_rounded,
                  size: 40,
                  bg: callout ? DJ.goldSoft : DJ.tealSoft,
                  fg: callout ? DJ.goldDeep : DJ.teal,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.customer, style: dj(14.5, weight: 750)),
                      Text('${p.jobId} · ${DateFormat('d MMM').format(p.at)}${callout ? ' · call-out' : ''}', style: dj(12, color: DJ.mute)),
                    ],
                  ),
                ),
                Text('+${cedi(p.net)}', style: dj(16, weight: 850, color: DJ.teal)),
                Icon(_open ? Symbols.expand_less_rounded : Symbols.expand_more_rounded, color: DJ.faint),
              ],
            ),
            if (_open) ...[
              const SizedBox(height: 10),
              MoneyRow(callout ? 'Call-out fee' : 'Labour', ghs(p.labour)),
              if (!callout) MoneyRow('Commission (10%)', '– ${ghs(p.commission)}', muted: true),
              if (p.materials > 0) MoneyRow('Materials recovered', '+ ${ghs(p.materials)}'),
              DashedDivider(),
              MoneyRow('Net to wallet', ghs(p.net), strong: true),
            ],
          ],
        ),
      ),
    );
  }
}
