import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/screens/live_state.dart';
import 'package:djobs/shop/state/shop_store.dart';

class ShopEarningsScreen extends StatefulWidget {
  const ShopEarningsScreen({super.key});
  @override
  State<ShopEarningsScreen> createState() => _ShopEarningsScreenState();
}

class _ShopEarningsScreenState extends State<ShopEarningsScreen> {
  Timer? _tick; // keeps the countdown fresh

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final next = s.nextPayout();
    final left = next.difference(DateTime.now().toUtc());
    final number = s.profile.momo.replaceAll(RegExp(r'\D'), '');
    final masked = number.length >= 4 ? '•••• ${number.substring(number.length - 4)}' : '';
    final soft = DJ.cream.withValues(alpha: .75);
    Future<void> reload() => s.loadEarnings(context.read<DjobsApi>());
    final waiting = s.live && s.earningsState != Live.ready;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: DJ.teal,
        onRefresh: s.live ? reload : () async {},
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
        children: [
          Text('Earnings', style: djDisplay(32)),
          const SizedBox(height: 16),
          if (waiting)
            LiveStateView(state: s.earningsState, what: 'Earnings', error: s.earningsError, onRetry: reload)
          else ...[
          Reveal(
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(gradient: DJ.heroGradient, borderRadius: BorderRadius.circular(28), boxShadow: DJ.floating),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ready to be paid', style: dj(15, weight: 600, color: soft)),
                  const SizedBox(height: 4),
                  CountUp(s.balance, format: ghs, style: djDisplay(42, color: DJ.cream)),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      SizedBox.square(
                        dimension: 54,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: 1 - (left.inMinutes / (19 * 60)).clamp(0.0, 1.0)),
                              duration: const Duration(milliseconds: 1100),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, _) => CircularProgressIndicator(
                                value: v,
                                strokeWidth: 5,
                                strokeCap: StrokeCap.round,
                                color: DJ.gold,
                                backgroundColor: DJ.cream.withValues(alpha: .14),
                              ),
                            ),
                            const Icon(Symbols.schedule_rounded, color: DJ.gold, size: 24),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Next payout at ${DateFormat('HH:mm').format(next)}', style: dj(16, weight: 750, color: DJ.cream)),
                            Text(
                              s.payoutSchedule ?? 'In ${left.inHours} h ${left.inMinutes % 60} min, to ${s.profile.network} $masked',
                              style: dj(13, color: soft, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          DjCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sold so far', style: dj(13, color: DJ.mute)),
                      CountUp(s.sales, format: ghs, style: dj(21, weight: 800)),
                    ],
                  ),
                ),
                Container(width: 1, height: 40, color: DJ.line, margin: const EdgeInsets.symmetric(horizontal: 16)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Orders paid', style: dj(13, color: DJ.mute)),
                      CountUp(s.paidOrders.toDouble(), format: (v) => '${v.round()}', style: dj(21, weight: 800)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionLabel('Sent to your MoMo'),
          if (s.payouts.isEmpty)
            Text('Your first payout shows here after a customer pays for an order.', style: dj(14.5, color: DJ.mute, height: 1.5)),
          for (final (i, p) in s.payouts.indexed)
            Reveal(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    IconTile(Symbols.north_east_rounded),
                    const SizedBox(width: 14),
                    Expanded(child: Text(DateFormat('EEE d MMM').format(p.at), style: dj(15, weight: 700))),
                    Text(ghs(p.amount), style: dj(15, weight: 750, tabular: true)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }
}
