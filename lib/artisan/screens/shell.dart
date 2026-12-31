import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/artisan/widgets/glass_tab_bar.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/earnings/earnings_screen.dart';
import 'package:djobs/artisan/screens/grow/grow_screen.dart';
import 'package:djobs/artisan/screens/jobs/jobs_screen.dart';
import 'package:djobs/artisan/screens/market/market_screen.dart';
import 'package:djobs/artisan/screens/profile/profile_screen.dart';

class ArtisanShell extends StatefulWidget {
  const ArtisanShell({super.key});

  /// 0 Jobs, 1 Market, 2 Earnings, 3 Grow, 4 Profile.
  static void goTab(BuildContext context, int i) => context.findAncestorStateOfType<_ArtisanShellState>()?.setTab(i);
  @override
  State<ArtisanShell> createState() => _ArtisanShellState();
}

class _ArtisanShellState extends State<ArtisanShell> {
  int _tab = 0;
  void setTab(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final needsAction = w.job != null && (w.job!.status == ArtStatus.request || w.job!.active);
    return PopScope(
      // Back on another tab goes to Jobs first, like most apps.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _tab != 0) setTab(0);
      },
      child: Scaffold(
        extendBody: true,
        body: FadeIndexedStack(
          index: _tab,
          children: const [JobsScreen(), MarketScreen(), EarningsScreen(), GrowScreen(), ProfileScreen(asTab: true)],
        ),
        bottomNavigationBar: GlassTabBar(
          active: _tab,
          onChanged: setTab,
          badgeIndex: needsAction && _tab != 0 ? 0 : null,
          items: const [
            (Symbols.work_rounded, 'Jobs'),
            (Symbols.storefront_rounded, 'Market'),
            (Symbols.account_balance_wallet_rounded, 'Earnings'),
            (Symbols.school_rounded, 'Grow'),
            (Symbols.person_rounded, 'Profile'),
          ],
        ),
      ),
    );
  }
}
