import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/state/shop_store.dart' show shopCategories;

List<Json> _rows(Json r) {
  final d = r['data'];
  final list = d is List ? d : (d is Map && d['data'] is List ? d['data'] as List : const []);
  return [for (final x in list) if (x is Map) Map<String, dynamic>.from(x)];
}

String _str(Object? v) => v == null ? '' : '$v'.trim();

String _place(Json shop) {
  final d = shop['district'];
  final district = d is Map ? _str(d['name']) : _str(d);
  return [_str(shop['address']), district].where((x) => x.isNotEmpty).join(' · ');
}

/// The servers answer this way when the market isn't open (yet) for this account or area.
bool _closed(ApiException e) => const {403, 404, 405, 501}.contains(e.status);

/// D-JOBS Market: real shops and products from the server (GET /market/shops…).
/// Materials are bought for a job in progress (the customer pays); otherwise it's for browsing.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});
  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  List<Json>? _shops;
  String? _error;
  bool _notOpen = false;
  String _cat = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = context.read<DjobsApi>();
    setState(() => _error = null);
    try {
      final shops = _rows(await api.listMarketShops());
      if (!mounted) return;
      setState(() {
        _shops = shops;
        _notOpen = shops.isEmpty;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (_closed(e)) {
          _shops = const [];
          _notOpen = true;
        } else {
          _error = e.offline ? 'No internet. Pull down to try again.' : e.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final job = w.job;
    final forJob = job != null &&
        job.status == ArtStatus.inProgress &&
        job.serverId != null &&
        job.materials == null;
    final shops = _shops;
    final cats = <String>{
      for (final s in shops ?? const <Json>[])
        if (_str(s['category']).isNotEmpty) _str(s['category']),
    }.toList();
    final shown = (shops ?? const <Json>[])
        .where((s) => _cat.isEmpty || _str(s['category']) == _cat)
        .toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TopBar(title: 'D-JOBS Market', sub: 'Verified shops · shop prices'),
            Expanded(
              child: RefreshIndicator(
                color: DJ.teal,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                  children: [
                    if (forJob && !_notOpen)
                      _Banner(
                        icon: Symbols.assignment_rounded,
                        text: 'Adding materials for ${job.customerFirst}’s job. Pick a shop, choose items, and send the estimate. Nothing is charged until the customer pays.',
                      ),
                    if (_error != null) ...[
                      ErrorBanner(_error!),
                      DjButton('Try again', icon: Symbols.refresh_rounded, variant: BtnVariant.secondary, onPressed: _load),
                    ] else if (shops == null)
                      for (var i = 0; i < 4; i++)
                        Padding(padding: const EdgeInsets.only(bottom: 10), child: Shimmer(height: 76, radius: 18))
                    else if (_notOpen)
                      _NotOpen(onRefresh: _load)
                    else ...[
                      if (cats.length > 1)
                        SizedBox(
                          height: 44,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: DjChip('All', active: _cat.isEmpty, onTap: () => setState(() => _cat = '')),
                              ),
                              for (final c in cats)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: DjChip(shopCategories[c]?.$1 ?? c, active: _cat == c, onTap: () => setState(() => _cat = c)),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      for (final (i, s) in shown.indexed)
                        Reveal(
                          index: i,
                          child: _ShopCard(
                            shop: s,
                            onTap: () => djPush(
                              context,
                              ShopProductsScreen(
                                shop: s,
                                jobId: forJob ? job.serverId : null,
                                customer: forJob ? job.customerFirst : null,
                              ),
                            ),
                          ),
                        ),
                      if (!forJob)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'To buy materials, start a job first. Materials are added to the job and paid by the customer.',
                            style: dj(12.5, color: DJ.mute, height: 1.45),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
    child: Row(
      children: [
        Icon(icon, color: DJ.teal),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: dj(13.5, weight: 600, color: DJ.teal, height: 1.4))),
      ],
    ),
  );
}

/// The market isn't open yet (no shops, or the server doesn't offer it here).
class _NotOpen extends StatelessWidget {
  const _NotOpen({required this.onRefresh});
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) => DjCard(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: DJ.goldSoft, shape: BoxShape.circle),
          child: Icon(Symbols.storefront_rounded, size: 36, color: DJ.goldDeep),
        ),
        const SizedBox(height: 14),
        Text('The market isn’t open yet', textAlign: TextAlign.center, style: djDisplay(20, weight: 800)),
        const SizedBox(height: 6),
        Text(
          'Currently not available. Shops are joining D-JOBS, and you’ll be able to get materials here soon.',
          textAlign: TextAlign.center,
          style: dj(13.5, color: DJ.mute, height: 1.45),
        ),
        const SizedBox(height: 16),
        DjButton('Check again', icon: Symbols.refresh_rounded, variant: BtnVariant.secondary, onPressed: onRefresh),
      ],
    ),
  );
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({required this.shop, required this.onTap});
  final Json shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = shopCategories[_str(shop['category'])];
    final place = _place(shop);
    final count = (shop['products_count'] ?? shop['product_count']) as num?;
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Row(
        children: [
          IconTile(cat?.$2 ?? Symbols.storefront_rounded, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_str(shop['name']).isEmpty ? 'Shop' : _str(shop['name']), style: dj(15.5, weight: 800), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (place.isNotEmpty)
                  Text(place, style: dj(12.5, color: DJ.mute), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  [
                    if (cat != null) cat.$1,
                    if (count != null) '${count.toInt()} product${count == 1 ? '' : 's'}',
                  ].join(' · '),
                  style: dj(12, weight: 650, color: DJ.teal),
                ),
              ],
            ),
          ),
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    );
  }
}

/// One shop's products. With a job in progress, pick quantities and send the estimate.
class ShopProductsScreen extends StatefulWidget {
  const ShopProductsScreen({super.key, required this.shop, this.jobId, this.customer});
  final Json shop;
  final String? jobId, customer;

  @override
  State<ShopProductsScreen> createState() => _ShopProductsScreenState();
}

class _ShopProductsScreenState extends State<ShopProductsScreen> {
  List<Json>? _items;
  String? _error;
  bool _sending = false;
  final Map<String, int> _qty = {};

  String get _shopId => _str(widget.shop['id']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = context.read<DjobsApi>();
    setState(() => _error = null);
    try {
      final items = _rows(await api.listMarketProducts(_shopId));
      if (mounted) setState(() => _items = items.where((p) => p['active'] != false).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (_closed(e)) {
          _items = const [];
        } else {
          _error = e.offline ? 'No internet. Pull down to try again.' : e.message;
        }
      });
    }
  }

  double _price(Json p) => ((p['price'] as num?) ?? 0) / 100;
  int _stock(Json p) => ((p['stock'] as num?) ?? 0).toInt() - ((p['reserved'] as num?) ?? 0).toInt();

  double get _total => (_items ?? const <Json>[]).fold(0, (t, p) => t + _price(p) * (_qty[_str(p['id'])] ?? 0));
  int get _count => _qty.values.fold(0, (a, b) => a + b);

  void _change(Json p, int by) {
    final id = _str(p['id']);
    final next = ((_qty[id] ?? 0) + by).clamp(0, _stock(p) > 0 ? _stock(p) : 0);
    HapticFeedback.selectionClick();
    setState(() => next == 0 ? _qty.remove(id) : _qty[id] = next);
  }

  Future<void> _send() async {
    final job = widget.jobId;
    if (job == null || _count == 0 || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().estimateMaterials(job, _shopId, Map.of(_qty));
      if (!mounted) return;
      await context.read<WorkStore>().refresh();
      if (!mounted) return;
      await showDjSheet<void>(
        context,
        builder: (sheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Symbols.check_circle_rounded, size: 48, fill: 1, color: DJ.teal),
            const SizedBox(height: 10),
            Text('Estimate sent', textAlign: TextAlign.center, style: djDisplay(21, weight: 800)),
            const SizedBox(height: 6),
            Text(
              '${widget.customer ?? 'The customer'} will see it and pay. The shop prepares it after that.',
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 18),
            DjButton('OK', onPressed: () => Navigator.pop(sheet)),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.fields.values.expand((v) => v).firstOrNull ?? e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final canBuy = widget.jobId != null;
    final name = _str(widget.shop['name']).isEmpty ? 'Shop' : _str(widget.shop['name']);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: name, sub: _place(widget.shop).isEmpty ? null : _place(widget.shop), onBack: () => Navigator.pop(context)),
            Expanded(
              child: RefreshIndicator(
                color: DJ.teal,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  children: [
                    if (!canBuy)
                      _Banner(
                        icon: Symbols.info_rounded,
                        text: 'You can look at prices here. To buy, start a job first: materials are added to the job and paid by the customer.',
                      ),
                    if (_error != null) ...[
                      ErrorBanner(_error!),
                      if (items == null) DjButton('Try again', icon: Symbols.refresh_rounded, variant: BtnVariant.secondary, onPressed: _load),
                    ],
                    if (items == null && _error == null)
                      for (var i = 0; i < 5; i++)
                        Padding(padding: const EdgeInsets.only(bottom: 10), child: Shimmer(height: 68, radius: 16))
                    else if (items != null && items.isEmpty)
                      DjCard(
                        child: Text('This shop hasn’t added products yet. Currently not available.', style: dj(14, color: DJ.mute, height: 1.45)),
                      )
                    else if (items != null)
                      for (final (i, p) in items.indexed)
                        Reveal(
                          index: i,
                          child: _ProductRow(
                            p: p,
                            price: _price(p),
                            stock: _stock(p),
                            qty: _qty[_str(p['id'])] ?? 0,
                            canBuy: canBuy,
                            onAdd: () => _change(p, 1),
                            onRemove: () => _change(p, -1),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            if (canBuy && _count > 0)
              FooterBar(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$_count item${_count == 1 ? '' : 's'}', style: dj(12.5, color: DJ.mute)),
                          Text(ghs(_total), style: dj(18, weight: 850)),
                        ],
                      ),
                    ),
                    DjButton(
                      'Send to ${widget.customer ?? 'customer'}',
                      expand: false,
                      icon: Symbols.send_rounded,
                      loading: _sending,
                      onPressed: _sending ? null : _send,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.p,
    required this.price,
    required this.stock,
    required this.qty,
    required this.canBuy,
    required this.onAdd,
    required this.onRemove,
  });
  final Json p;
  final double price;
  final int stock, qty;
  final bool canBuy;
  final VoidCallback onAdd, onRemove;

  @override
  Widget build(BuildContext context) {
    final cat = shopCategories[_str(p['category'])];
    final unit = _str(p['unit']);
    final out = stock <= 0;
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          IconTile(cat?.$2 ?? Symbols.inventory_2_rounded, size: 46, radius: 14, bg: DJ.sand, fg: DJ.navy),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_str(p['name']), style: dj(14.5, weight: 750), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  '${ghs(price)}${unit.isEmpty ? '' : ' / $unit'}',
                  style: dj(13, weight: 700, color: DJ.teal),
                ),
                if (out) Text('Out of stock', style: dj(12, weight: 650, color: DJ.red)),
              ],
            ),
          ),
          if (canBuy && !out)
            qty == 0
                ? IconBtn(Symbols.add_rounded, bg: DJ.tealSoft, color: DJ.teal, size: 40, onTap: onAdd)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconBtn(Symbols.remove_rounded, bg: DJ.sand, color: DJ.navy, size: 36, onTap: onRemove),
                      SizedBox(
                        width: 32,
                        child: Text('$qty', textAlign: TextAlign.center, style: dj(15, weight: 800)),
                      ),
                      IconBtn(Symbols.add_rounded, bg: DJ.tealSoft, color: DJ.teal, size: 36, onTap: qty >= stock ? null : onAdd),
                    ],
                  ),
        ],
      ),
    );
  }
}
