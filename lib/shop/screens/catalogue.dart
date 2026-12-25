import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/state/shop_store.dart';

class CatalogueScreen extends StatefulWidget {
  const CatalogueScreen({super.key});
  @override
  State<CatalogueScreen> createState() => _CatalogueScreenState();
}

class _CatalogueScreenState extends State<CatalogueScreen> {
  int _view = 0;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final hidden = s.products.where((p) => !p.active).toList();
    final list = [
      s.products.where((p) => p.active).toList(),
      s.lowStock,
      hidden,
    ][_view].where((p) => p.name.toLowerCase().contains(_q)).toList();
    final limit = s.profile.plan.limit;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Products', style: djDisplay(32)),
                    Text(limit == null ? '${s.listed} on sale' : '${s.listed} of $limit on sale', style: dj(14, color: DJ.mute)),
                  ],
                ),
              ),
              Semantics(
                label: 'Add many products',
                child: IconBtn(Symbols.upload_file_rounded, bg: DJ.sand, size: 48, onTap: () => djPush(context, const ImportScreen())),
              ),
              const SizedBox(width: 8),
              Semantics(
                label: 'Add a product',
                child: IconBtn(
                  Symbols.add_rounded,
                  bg: DJ.teal,
                  color: Colors.white,
                  size: 48,
                  iconSize: 26,
                  onTap: () => djPush(context, const ProductScreen()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DjInput(hint: 'Find a product', prefixIcon: Symbols.search_rounded, onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
          const SizedBox(height: 12),
          SlideTabs(
            labels: ['On sale', 'Low (${s.lowStock.length})', 'Hidden (${hidden.length})'],
            index: _view,
            onChanged: (i) => setState(() => _view = i),
          ),
          const SizedBox(height: 16),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 44),
              child: Column(
                children: [
                  PopIn(child: IconTile(_view == 1 ? Symbols.task_alt_rounded : Symbols.inventory_2_rounded, size: 76, radius: 26)),
                  const SizedBox(height: 16),
                  Text(
                    _q.isNotEmpty ? 'Nothing matches “$_q”' : const ['Add your first product', 'Nothing is running low', 'Nothing is hidden'][_view],
                    textAlign: TextAlign.center,
                    style: dj(18, weight: 800),
                  ),
                  if (_view == 0 && _q.isEmpty) ...[
                    const SizedBox(height: 16),
                    DjButton('Add a product', icon: Symbols.add_rounded, expand: false, onPressed: () => djPush(context, const ProductScreen())),
                  ],
                ],
              ),
            ),
          for (final (i, p) in list.indexed)
            Reveal(
              key: ValueKey('$_view${p.id}'),
              index: i,
              child: _ProductCard(p: p),
            ),
        ],
      ),
    );
  }
}

class ProductIcon extends StatelessWidget {
  const ProductIcon(this.category, {super.key, this.size = 58});
  final String category;
  final double size;
  @override
  Widget build(BuildContext context) => IconTile(shopCategories[category]!.$2, size: size, radius: size * .3, bg: DJ.sand, fg: DJ.navy);
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.p});
  final ShopProduct p;

  static Future<void> _stock(BuildContext context, ShopStore s, ShopProduct p, int v) async {
    if (!s.live) return s.setStock(p, v);
    final messenger = ScaffoldMessenger.of(context);
    final err = await s.setStockLive(context.read<DjobsApi>(), p, v);
    if (err != null) messenger.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(err)));
  }
  @override
  Widget build(BuildContext context) {
    final s = context.read<ShopStore>();
    final color = p.out ? DJ.red : (p.low ? DJ.goldInk : DJ.teal);
    final less = p.available > 0;
    return DjCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      onTap: () => djPush(context, ProductScreen(product: p)),
      child: Column(
        children: [
          Row(
            children: [
              Hero(tag: 'prod-${p.id}', child: ProductIcon(p.category)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(15, weight: 750)),
                    Text('${cedi(p.price)} per ${p.unit}', style: dj(13.5, color: DJ.mute)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Roll(
                      child: Text(p.out ? 'Out of stock' : '${p.available} to sell', key: ValueKey(p.available), style: dj(14, weight: 750, color: color)),
                    ),
                    if (p.reserved > 0) Text('${p.reserved} reserved', style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(22)),
                child: Row(
                  children: [
                    Semantics(
                      label: 'One less',
                      child: IconBtn(
                        Symbols.remove_rounded,
                        iconSize: 20,
                        color: less ? DJ.navy : DJ.faint,
                        // A no-op keeps a tap here from opening the product.
                        onTap: () => less ? _stock(context, s, p, p.stock - 1) : null,
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Center(
                        child: Text('${p.stock}', style: dj(15, weight: 800, tabular: true)),
                      ),
                    ),
                    Semantics(
                      label: 'One more',
                      child: IconBtn(Symbols.add_rounded, iconSize: 20, onTap: () => _stock(context, s, p, p.stock + 1)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key, this.product});
  final ShopProduct? product;
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late final ShopProduct? _p = widget.product;
  late final _name = TextEditingController(text: _p?.name);
  late final _price = TextEditingController(text: _p == null ? '' : _p.price.toStringAsFixed(_p.price % 1 == 0 ? 0 : 2));
  late final _stock = TextEditingController(text: _p == null ? '' : '${_p.stock}');
  late final _unit = TextEditingController(text: _p?.unit ?? 'piece');
  late final _desc = TextEditingController(text: _p?.description);
  late String _cat = _p?.category ?? context.read<ShopStore>().profile.category;
  late bool _active = _p?.active ?? true;
  bool _saving = false;

  double get _pv => double.tryParse(_price.text) ?? 0;
  int get _sv => int.tryParse(_stock.text) ?? -1;
  bool get _ok => _name.text.trim().length >= 3 && _pv > 0 && _sv >= (_p?.reserved ?? 0) && _unit.text.trim().isNotEmpty;

  @override
  void dispose() {
    for (final c in [_name, _price, _stock, _unit, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = context.read<ShopStore>();
    if (s.live) return _saveLive(s);
    final p = _p ?? ShopProduct(id: s.newId(), name: '', category: _cat, unit: '', price: 0, stock: 0, active: _active);
    final err = (_p == null ? null : s.setActive(p, _active)) ??
        s.saveProduct(
          p
            ..name = _name.text.trim()
            ..category = _cat
            ..unit = _unit.text.trim()
            ..price = r2(_pv)
            ..stock = _sv
            ..description = _desc.text.trim(),
        );
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(err)));
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
  }

  /// Signed in: the server keeps the product; nothing changes here unless it says yes.
  Future<void> _saveLive(ShopStore s) async {
    FocusScope.of(context).unfocus();
    final base = _p;
    final draft = ShopProduct(
      id: base?.id ?? '',
      name: _name.text.trim(),
      category: _cat,
      unit: _unit.text.trim(),
      price: r2(_pv),
      stock: _sv,
      reserved: base?.reserved ?? 0,
      description: _desc.text.trim(),
      active: _active,
    );
    setState(() => _saving = true);
    final err = await s.saveLive(context.read<DjobsApi>(), draft, isNew: base == null);
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(err)));
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    void refresh(String _) => setState(() {});
    final icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
      child: ProductIcon(_cat, key: ValueKey(_cat), size: 104),
    );
    final reserved = _p?.reserved ?? 0;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: _p == null ? 'New product' : 'Edit product', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 30),
                children: [
                  Center(child: _p == null ? icon : Hero(tag: 'prod-${_p.id}', child: icon)),
                  const SizedBox(height: 24),
                  DjField(
                    label: 'Name',
                    child: DjInput(controller: _name, hint: 'PVC pipe ½" · 3 m', onChanged: refresh),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DjField(
                          label: 'Price (₵)',
                          child: DjInput(
                            controller: _price,
                            hint: '0.00',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}\.?\d{0,2}'))],
                            onChanged: refresh,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DjField(
                          label: 'Sold per',
                          child: DjInput(controller: _unit, hint: 'piece', onChanged: refresh),
                        ),
                      ),
                    ],
                  ),
                  DjField(
                    label: 'In stock',
                    helper: reserved > 0 ? '$reserved reserved for orders, so it can’t go below that.' : null,
                    child: DjInput(
                      controller: _stock,
                      hint: '0',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      onChanged: refresh,
                    ),
                  ),
                  DjField(
                    label: 'Category',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in shopCategories.entries)
                          DjChip(e.value.$1, icon: e.value.$2, active: _cat == e.key, onTap: () => setState(() => _cat = e.key)),
                      ],
                    ),
                  ),
                  DjField(
                    label: 'Description (optional)',
                    child: DjInput(controller: _desc, maxLines: 4, minLines: 2),
                  ),
                  if (_p != null)
                    DjCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('On sale', style: dj(15.5, weight: 750)),
                                Text(_active ? 'Artisans can order it.' : 'Hidden from artisans.', style: dj(13, color: DJ.mute)),
                              ],
                            ),
                          ),
                          Switch(value: _active, onChanged: (v) => setState(() => _active = v)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            FooterBar(child: DjButton(_p == null ? 'Add product' : 'Save changes', loading: _saving, onPressed: _ok && !_saving ? _save : null)),
          ],
        ),
      ),
    );
  }
}

/// Many products at once. Nothing is published unless every row is right.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});
  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  static const _sample =
      'name,category,price,stock,unit,description\n'
      'Gate valve 1 inch,plumbing,75,18,piece,Brass\n'
      'Angle valve ½ inch,plumbing,42,30,piece,\n'
      'Shower rose,plumbing,60,12,piece,Chrome 8 inch';
  final _text = TextEditingController();
  CsvResult? _result;
  int? _published;
  bool _sending = false;
  String? _serverError;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _check() {
    FocusScope.of(context).unfocus();
    setState(() => _result = context.read<ShopStore>().parseCsv(_text.text));
  }

  @override
  Widget build(BuildContext context) {
    final n = _published;
    if (n != null) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                const SuccessMark(size: 160),
                const SizedBox(height: 20),
                Text('$n product${n == 1 ? '' : 's'} on sale', style: djDisplay(28)),
                const Spacer(),
                DjButton('See my products', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
        ),
      );
    }
    final r = _result;
    final good = r != null && r.errors.isEmpty;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Add many at once', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 30),
                children: [
                  Text(
                    'Paste rows with commas between columns. If one row is wrong nothing is added, so you can fix it first.',
                    style: dj(15, color: DJ.mute, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  Text('name, category, price, stock, unit, description', style: djMono(12.5, color: DJ.teal)),
                  const SizedBox(height: 16),
                  DjInput(
                    controller: _text,
                    mono: true,
                    minLines: 6,
                    maxLines: 12,
                    hint: 'Gate valve,plumbing,75,18,piece',
                    onChanged: (_) => setState(() {
                      _result = null;
                      _serverError = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  // The demo shop can fill in example rows; a real shop only adds its own.
                  if (!context.read<ShopStore>().live) ...[
                    DjButton(
                      'Try an example',
                      variant: BtnVariant.ghost,
                      height: 44,
                      onPressed: () => setState(() {
                        _text.text = _sample;
                        _result = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_serverError != null) ...[
                    ErrorBanner(_serverError!),
                    const SizedBox(height: 10),
                  ],
                  if (r != null)
                    for (final (i, e) in r.errors.indexed)
                      Reveal(
                        key: ValueKey(e),
                        index: i,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(14)),
                          child: Row(
                            children: [
                              Icon(Symbols.error_rounded, color: DJ.red, size: 20),
                              const SizedBox(width: 10),
                              Expanded(child: Text(e, style: dj(13.5, weight: 600, color: DJ.red, height: 1.4))),
                            ],
                          ),
                        ),
                      ),
                  if (good)
                    for (final (i, p) in r.rows.indexed)
                      Reveal(
                        key: ValueKey(p.id),
                        index: i,
                        child: DjCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              ProductIcon(p.category, size: 44),
                              const SizedBox(width: 12),
                              Expanded(child: Text(p.name, style: dj(14.5, weight: 700))),
                              Text('${cedi(p.price)} · ${p.stock}', style: dj(14, weight: 650, color: DJ.mute)),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
            FooterBar(
              child: good
                  ? DjButton(
                      'Add ${r.rows.length} product${r.rows.length == 1 ? '' : 's'}',
                      variant: BtnVariant.gold,
                      loading: _sending,
                      onPressed: _sending
                          ? null
                          : () async {
                              final s = context.read<ShopStore>();
                              if (!s.live) {
                                s.publish(r.rows);
                                HapticFeedback.mediumImpact();
                                setState(() => _published = r.rows.length);
                                return;
                              }
                              setState(() {
                                _sending = true;
                                _serverError = null;
                              });
                              final (n, err) = await s.importLive(context.read<DjobsApi>(), _text.text);
                              if (!mounted) return;
                              setState(() => _sending = false);
                              if (err != null) {
                                HapticFeedback.heavyImpact();
                                setState(() => _serverError = err);
                                return;
                              }
                              HapticFeedback.mediumImpact();
                              setState(() => _published = n);
                            },
                    )
                  : DjButton('Check my rows', onPressed: _text.text.trim().isEmpty ? null : _check),
            ),
          ],
        ),
      ),
    );
  }
}
