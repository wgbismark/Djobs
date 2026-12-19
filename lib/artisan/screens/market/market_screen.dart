import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/screens/grow/plans_screen.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/shell.dart';

class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});
  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  String _cat = 'All';

  /// One shop per order, so ask before starting a new basket.
  void _add(BuildContext context, WorkStore w, String id) {
    if (w.fitsCart(id)) return w.addToCart(id);
    showDjSheet(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Start a new basket?', style: dj(20, weight: 800)),
          const SizedBox(height: 8),
          Text(
            'An order comes from one shop. Your basket has items from ${shops[productById(w.cart.keys.first).shop]!.name}.',
            style: dj(15, color: DJ.mute, height: 1.5),
          ),
          const SizedBox(height: 20),
          DjButton(
            'Empty it and add this',
            onPressed: () {
              Navigator.pop(ctx);
              w.addToCart(id);
            },
          ),
          const SizedBox(height: 8),
          DjButton('Keep my basket', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final cats = [
      'All',
      ...{for (final p in products) p.cat},
    ];
    final list = products.where((p) => _cat == 'All' || p.cat == _cat).toList();
    final forJob = w.job?.status == ArtStatus.inProgress && w.job!.materials == null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TopBar(title: 'D-JOBS Market', sub: 'Verified shops · shop prices, no mark-up'),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 0, 20, w.cart.isEmpty ? 120 : 200),
                children: [
                  if (forJob)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          Icon(Symbols.assignment_rounded, color: DJ.teal),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Building a materials estimate for ${w.job!.customerFirst} (${w.job!.id}). Nothing is charged until delivery.',
                              style: dj(13.5, weight: 600, color: DJ.teal, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (!w.plans.contains(ArtisanPlan.marketPro))
                    Tap(
                      onTap: () => djPush(context, const PlansScreen()),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(colors: [DJ.heroA, DJ.heroB]),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('MARKET PRO · ₵$planMarketPro/MO', style: dj(11, weight: 850, color: DJ.gold, spacing: .1)),
                                  const SizedBox(height: 4),
                                  Text('5% off materials from D-JOBS shops', style: dj(15, weight: 750, color: DJ.cream)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(12)),
                              child: Text('See it', style: dj(13, weight: 800, color: DJ.ink)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: cats.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => DjChip(cats[i], active: _cat == cats[i], onTap: () => setState(() => _cat = cats[i])),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final (i, p) in list.indexed)
                    Rise(
                      key: ValueKey(p.id),
                      index: i,
                      child: DjCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            IconTile(p.icon, size: 56, radius: 14, bg: DJ.sand, fg: DJ.navy),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name, style: dj(14.5, weight: 750)),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Icon(Symbols.verified_rounded, size: 14, fill: 1, color: DJ.gold),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          shops[p.shop]!.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: dj(12, color: DJ.mute),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(cedi(p.price), style: dj(16, weight: 850)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _Stepper(qty: w.cart[p.id] ?? 0, onAdd: () => _add(context, w, p.id), onRemove: () => w.removeFromCart(p.id)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomSheet: w.cart.isEmpty
          ? null
          : Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.floating),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${w.cart.values.fold(0, (a, b) => a + b)} items', style: dj(12.5, color: DJ.mute)),
                        Text(ghs(w.cartTotal), style: dj(18, weight: 850)),
                      ],
                    ),
                  ),
                  DjButton(
                    forJob ? 'Send estimate to ${w.job!.customerFirst}' : 'Buy with wallet',
                    expand: false,
                    height: 48,
                    variant: forJob ? BtnVariant.gold : BtnVariant.primary,
                    icon: forJob ? Symbols.send_rounded : Symbols.account_balance_wallet_rounded,
                    onPressed: () {
                      if (forJob) {
                        w.sendMaterialsEstimate();
                        ArtisanShell.goTab(context, 0);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Wallet purchases arrive with the backend.')),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.qty, required this.onAdd, required this.onRemove});
  final int qty;
  final VoidCallback onAdd, onRemove;
  @override
  Widget build(BuildContext context) {
    if (qty == 0) {
      return Tap(
        onTap: onAdd,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: DJ.navy, borderRadius: BorderRadius.circular(19)),
          child: Row(
            children: [
              Icon(Symbols.add_rounded, size: 18, color: DJ.paper),
              const SizedBox(width: 4),
              Text('Add', style: dj(13.5, weight: 750, color: DJ.paper)),
            ],
          ),
        ),
      );
    }
    return Container(
      height: 38,
      decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(19)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconBtn(Symbols.remove_rounded, size: 38, iconSize: 18, onTap: onRemove),
          Text('$qty', style: dj(15, weight: 800)),
          IconBtn(Symbols.add_rounded, size: 38, iconSize: 18, onTap: onAdd),
        ],
      ),
    );
  }
}
