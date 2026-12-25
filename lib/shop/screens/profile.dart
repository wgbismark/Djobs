import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/plan_card.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/account/account_screen.dart' show AppearancePicker;
import 'package:djobs/shop/screens/orders.dart' show CodeCard, ago;
import 'package:djobs/shop/state/shop_store.dart';

class ShopProfileScreen extends StatelessWidget {
  const ShopProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final p = s.profile;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
        children: [
          Row(
            children: [
              IconTile(Symbols.storefront_rounded, size: 64, radius: 22, bg: DJ.goldSoft, fg: DJ.goldDeep),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: dj(19, weight: 800, height: 1.2)),
                    const SizedBox(height: 6),
                    VerifiedPill(label: 'Verified shop'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          CodeCard(code: p.code ?? ''),
          SectionLabel('Shop details'),
          DjCard(
            child: Column(
              children: [
                _Detail('Sells', shopCategories[p.category]!.$1),
                _Detail('Address', p.address),
                _Detail('District', p.district),
                _Detail('Registration', p.regNo),
                _Detail('Paid to', '${p.network} ${p.momo}'),
              ],
            ),
          ),
          SectionLabel('Plan'),
          DjCard(
            onTap: () => djPush(context, const ShopPlanScreen()),
            child: Row(
              children: [
                IconTile(Symbols.workspace_premium_rounded),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.plan.label, style: dj(15.5, weight: 750)),
                      Text(
                        p.nextPlan == null ? '₵${p.plan.fee} a month' : 'Moves to ${p.nextPlan!.label} next month',
                        style: dj(13, color: DJ.mute),
                      ),
                    ],
                  ),
                ),
                Icon(Symbols.chevron_right_rounded, color: DJ.faint),
              ],
            ),
          ),
          if (s.inbox.isNotEmpty) ...[
            SectionLabel('Latest'),
            for (final n in s.inbox.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.title, style: dj(14.5, weight: 700)),
                          Text(n.body, style: dj(13, color: DJ.mute, height: 1.4)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(ago(n.at), style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 20),
          AppearancePicker(),
          const SizedBox(height: 22),
          DjButton(
            'Use D-JOBS as someone else',
            variant: BtnVariant.secondary,
            icon: Symbols.swap_horiz_rounded,
            onPressed: () => context.read<RoleStore>().clear(),
          ),
          const SizedBox(height: 10),
          DjButton('Sign out', variant: BtnVariant.danger, icon: Symbols.logout_rounded, onPressed: s.signOut),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 104, child: Text(label, style: dj(14, color: DJ.mute))),
        Expanded(child: Text(value, style: dj(14, weight: 650))),
      ],
    ),
  );
}

class ShopPlanScreen extends StatelessWidget {
  const ShopPlanScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final p = s.profile;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Your plan', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  for (final (i, pl) in ShopPlan.values.indexed)
                    Reveal(
                      index: i,
                      child: PlanCard(
                        title: pl.label,
                        fee: pl.fee,
                        benefits: pl.benefits,
                        selected: (p.nextPlan ?? p.plan) == pl,
                        onTap: s.live ? null : () => s.changePlan(pl),
                      ),
                    ),
                  if (s.live)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          Icon(Symbols.info_rounded, color: DJ.goldInk),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'You’re on ${p.plan.label}. Changing plan in the app is currently not available. Contact D-JOBS to change it.',
                              style: dj(13.5, color: DJ.goldInk, weight: 650, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                  Text(
                    p.nextPlan == null
                        ? 'You’re on ${p.plan.label}. If you pick another, it starts next month.'
                        : 'You stay on ${p.plan.label} until your month ends, then move to ${p.nextPlan!.label}.',
                    style: dj(14, color: DJ.mute, height: 1.5),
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
