import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/screens/live_state.dart';
import 'package:djobs/shop/screens/shell.dart';
import 'package:djobs/shop/state/shop_store.dart';

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return DateFormat('d MMM').format(t);
}

(Color, Color) orderTint(MatStatus s) => switch (s) {
  MatStatus.paid => (DJ.tealSoft, DJ.teal),
  MatStatus.held || MatStatus.variance => (DJ.redSoft, DJ.red),
  MatStatus.confirmed || MatStatus.approved || MatStatus.estimate => (DJ.goldSoft, DJ.goldInk),
  _ => (DJ.sand, DJ.navy),
};

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _view = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final waiting = s.live && s.ordersState != Live.ready;
    final list = _view == 0 ? s.openOrders : s.doneOrders;
    final pack = s.orders.where((o) => o.toPack).length;
    final due = s.orders.where((o) => o.status == MatStatus.confirmed).fold<double>(0, (a, o) => a + o.total);
    final headline = waiting
        ? 'Your orders'
        : due > 0 ? '${cedi(due)} on its way' : (pack == 0 ? 'Nothing to pack' : '$pack order${pack == 1 ? '' : 's'} to pack');
    final low = s.lowStock.length;
    Future<void> reload() => s.loadOrders(context.read<DjobsApi>());
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: DJ.teal,
        onRefresh: s.live ? reload : () async {},
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
        children: [
          Text(s.profile.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14, weight: 650, color: DJ.mute)),
          const SizedBox(height: 2),
          Roll(
            child: Text(headline, key: ValueKey(headline), style: djDisplay(32)),
          ),
          const SizedBox(height: 18),
          if (low > 0)
            Reveal(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Tap(
                  onTap: () => ShopShell.goTab(context, 1),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(18)),
                    child: Row(
                      children: [
                        Icon(Symbols.production_quantity_limits_rounded, color: DJ.goldInk),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('$low product${low == 1 ? ' is' : 's are'} running low', style: dj(14.5, weight: 700, color: DJ.goldInk)),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.goldInk),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          SlideTabs(
            labels: ['Open (${s.openOrders.length})', 'Paid (${s.doneOrders.length})'],
            index: _view,
            onChanged: (i) => setState(() => _view = i),
          ),
          const SizedBox(height: 16),
          if (waiting)
            LiveStateView(state: s.ordersState, what: 'Orders', error: s.ordersError, onRetry: reload)
          else ...[
            if (list.isEmpty) _Empty(paid: _view == 1),
            for (final (i, o) in list.indexed)
              Reveal(
                key: ValueKey('$_view${o.ref}'),
                index: i,
                child: _OrderCard(o: o),
              ),
          ],
        ],
      ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.paid});
  final bool paid;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
    child: Column(
      children: [
        PopIn(child: IconTile(paid ? Symbols.payments_rounded : Symbols.shopping_basket_rounded, size: 76, radius: 26)),
        const SizedBox(height: 16),
        Text(paid ? 'No paid orders yet' : 'No open orders', style: dj(18, weight: 800)),
        const SizedBox(height: 6),
        Text(
          paid ? 'Orders move here once the customer pays.' : 'When a customer approves materials from your shop, the order lands here.',
          textAlign: TextAlign.center,
          style: dj(14.5, color: DJ.mute, height: 1.5),
        ),
      ],
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.o});
  final ShopOrder o;
  @override
  Widget build(BuildContext context) {
    final (label, _, icon) = orderState(o.status);
    final (bg, fg) = orderTint(o.status);
    return DjCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => djPush(context, OrderScreen(refNo: o.ref)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Hero(
                tag: 'order-${o.ref}',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: fg, size: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Roll(
                      child: Text(label, key: ValueKey(label), style: dj(15.5, weight: 750)),
                    ),
                    Text('${o.ref} · ${ago(o.at)}', style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
              Text(cedi(o.total), style: dj(18, weight: 800, tabular: true)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            o.lines.map((l) => '${l.qty} × ${l.name}').join(', '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: dj(13.5, color: DJ.mute, height: 1.4),
          ),
          const SizedBox(height: 12),
          OrderTrack(status: o.status),
        ],
      ),
    );
  }
}

/// Five-part progress strip that fills as the order moves.
class OrderTrack extends StatelessWidget {
  const OrderTrack({super.key, required this.status});
  final MatStatus status;

  static int step(MatStatus s) => switch (s) {
    MatStatus.estimate || MatStatus.approved || MatStatus.variance => 1,
    MatStatus.purchased => 2,
    MatStatus.delivered => 3,
    MatStatus.confirmed || MatStatus.held => 4,
    MatStatus.paid => 5,
  };

  @override
  Widget build(BuildContext context) {
    final bad = status == MatStatus.held || status == MatStatus.variance;
    return Semantics(
      label: 'Step ${step(status)} of 5',
      child: Row(
        children: [
          for (var i = 1; i <= 5; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == 5 ? 0 : 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: i <= step(status) ? 1 : 0),
                    duration: Duration(milliseconds: calm(context) ? 0 : 380 + i * 90),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) =>
                        LinearProgressIndicator(value: v, minHeight: 5, backgroundColor: DJ.navy.withValues(alpha: .1), color: bad ? DJ.red : DJ.teal),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class OrderScreen extends StatelessWidget {
  const OrderScreen({super.key, required this.refNo});
  final String refNo;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final i = s.orders.indexWhere((o) => o.ref == refNo);
    if (i < 0) return const Scaffold();
    final o = s.orders[i];
    final (label, sub, icon) = orderState(o.status);
    final (bg, fg) = orderTint(o.status);
    final packing = o.toPack;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: o.ref, sub: ago(o.at), onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(26)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Hero(
                          tag: 'order-${o.ref}',
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20)),
                            child: Icon(icon, color: fg, size: 32),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Roll(
                          child: Text(label, key: ValueKey(label), style: djDisplay(28, color: fg)),
                        ),
                        const SizedBox(height: 4),
                        Text(sub, style: dj(14.5, color: fg, height: 1.45)),
                        const SizedBox(height: 18),
                        OrderTrack(status: o.status),
                      ],
                    ),
                  ),
                  if (o.status == MatStatus.paid) const Center(child: SuccessMark(size: 120)),
                  SectionLabel(
                    'Items',
                    trailing: packing
                        ? Text('${o.packedCount} of ${o.lines.length} packed', style: dj(13, weight: 700, color: DJ.teal))
                        : null,
                  ),
                  for (final (n, l) in o.lines.indexed)
                    Reveal(
                      index: n + 1,
                      child: _Line(l: l, packing: packing, onTap: packing ? () => s.togglePacked(l) : null),
                    ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 350),
                    curve: DJ.sheetCurve,
                    child: packing && o.packedCount == o.lines.length
                        ? Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
                            child: Text(
                              'All packed and ready for the artisan to collect.',
                              style: dj(14, weight: 650, color: DJ.teal, height: 1.4),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  if (o.note != null) ...[SectionLabel('Note'), Text(o.note!, style: dj(15, height: 1.5))],
                  const SizedBox(height: 18),
                  DjCard(
                    child: Column(
                      children: [
                        if (o.discount > 0) MoneyRow('Market Pro discount', '– ${ghs(o.discount)}', muted: true),
                        MoneyRow('Order total', ghs(o.total), strong: true),
                        if (o.invoiceNo != null) MoneyRow('Invoice', o.invoiceNo!, muted: true),
                      ],
                    ),
                  ),
                  if (packing) ...[SectionLabel('Print this on the invoice'), CodeCard(code: s.profile.code ?? '')],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.l, required this.packing, this.onTap});
  final OrderLine l;
  final bool packing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    checked: packing ? l.packed : null,
    child: DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          if (packing) ...[
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: l.packed ? DJ.teal : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: l.packed ? DJ.teal : DJ.faint, width: 2),
              ),
              child: l.packed ? PopIn(child: const Icon(Symbols.check_rounded, size: 18, color: Colors.white, weight: 700)) : null,
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: packing && l.packed ? .5 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.name, style: dj(15, weight: 700, decoration: packing && l.packed ? TextDecoration.lineThrough : null)),
                  Text('${l.qty} × ${cedi(l.price)} per ${l.unit}', style: dj(13, color: DJ.mute)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(cedi(l.amount), style: dj(15, weight: 750, tabular: true)),
        ],
      ),
    ),
  );
}

/// The registry code, to copy onto invoices.
class CodeCard extends StatefulWidget {
  const CodeCard({super.key, required this.code});
  final String code;
  @override
  State<CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends State<CodeCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) => Tap(
    onTap: _copy,
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: DJ.heroGradient, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(widget.code, style: djMono(22, weight: 600, color: DJ.gold)),
                ),
                const SizedBox(height: 4),
                Text('A wrong code puts your payment on hold.', style: dj(13, color: DJ.cream.withValues(alpha: .75))),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              _copied ? Symbols.check_circle_rounded : Symbols.content_copy_rounded,
              key: ValueKey(_copied),
              fill: _copied ? 1 : 0,
              color: DJ.cream,
              semanticLabel: _copied ? 'Copied' : 'Copy code',
            ),
          ),
        ],
      ),
    ),
  );
}
