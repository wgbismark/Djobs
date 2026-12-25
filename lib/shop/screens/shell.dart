import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/widgets/glass_tab_bar.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/screens/catalogue.dart';
import 'package:djobs/shop/screens/earnings.dart';
import 'package:djobs/shop/screens/orders.dart';
import 'package:djobs/shop/screens/profile.dart';
import 'package:djobs/shop/state/shop_store.dart';

class ShopShell extends StatefulWidget {
  const ShopShell({super.key});
  static void goTab(BuildContext context, int i) => context.findAncestorStateOfType<_ShopShellState>()?.go(i);
  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell> {
  late int _tab;
  void go(int i) => setState(() => _tab = i);

  @override
  void initState() {
    super.initState();
    final s = context.read<ShopStore>();
    _tab = s.products.isEmpty ? 1 : 0; // a new shop starts on Products
    s.openedHome();
    if (s.live) {
      final api = context.read<DjobsApi>();
      s.loadOrders(api);
      s.loadEarnings(api);
    }
  }

  @override
  Widget build(BuildContext context) {
    final toPack = context.watch<ShopStore>().orders.any((o) => o.toPack);
    return Scaffold(
      extendBody: true,
      body: FadeIndexedStack(index: _tab, children: const [OrdersScreen(), CatalogueScreen(), ShopEarningsScreen(), ShopProfileScreen()]),
      bottomNavigationBar: GlassTabBar(
        active: _tab,
        onChanged: go,
        badgeIndex: toPack && _tab != 0 ? 0 : null,
        items: const [
          (Symbols.receipt_long_rounded, 'Orders'),
          (Symbols.inventory_2_rounded, 'Products'),
          (Symbols.account_balance_wallet_rounded, 'Earnings'),
          (Symbols.storefront_rounded, 'Shop'),
        ],
      ),
    );
  }
}
