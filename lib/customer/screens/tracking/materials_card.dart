import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Materials "delivered before paid" card on tracking (MP-01 … MP-12).
class MaterialsCard extends StatelessWidget {
  MaterialsCard({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final m = job.materials!;
    final a = artisanById(job.artisanId!);
    final actionable = const [MatStatus.estimate, MatStatus.variance, MatStatus.confirmed].contains(m.status);
    final (String title, String sub, String tone, String tag) = switch (m.status) {
      MatStatus.estimate => ('Materials estimate to review', '${m.items.length} items · ${ghs(m.total)} · nothing charged yet', 'gold', 'Review'),
      MatStatus.approved => ('Estimate approved', '${a.first} is buying at the named shop. Nothing charged yet.', 'teal', 'Approved'),
      MatStatus.variance => ('Price change to approve', 'Shop price is ${ghs((m.revised ?? m.total) - m.total)} above what you approved', 'red', 'Review'),
      MatStatus.purchased => ('Materials bought', '${a.first} is bringing them to you. You pay after delivery.', 'teal', 'Bought'),
      MatStatus.delivered => ('Your materials arrived', '${a.first} is checking them. Payment opens after confirmation.', 'teal', 'Delivered'),
      MatStatus.confirmed => ('Payment due for materials', 'Items confirmed · ${ghs(matDue(m))} incl. 2.5% protection fee', 'gold', 'Pay'),
      MatStatus.paid => ('Materials paid', '${ghs(matDue(m))} · held until the shop invoice validates', 'teal', 'Paid'),
      MatStatus.held => ('Payment held · not charged', 'Shop code didn’t validate · Case ${m.caseId} under review', 'red', 'Held'),
    };
    final border = tone == 'red'
        ? DJ.red
        : tone == 'gold'
        ? DJ.gold
        : DJ.line;
    final bg = tone == 'red'
        ? DJ.redSoft
        : tone == 'gold'
        ? DJ.goldSoft
        : DJ.tealSoft;
    final fg = tone == 'red'
        ? DJ.red
        : tone == 'gold'
        ? DJ.goldDeep
        : DJ.teal;

    return Rise(
      key: ValueKey(m.status),
      child: DjCard(
        margin: EdgeInsets.only(top: 14),
        border: border,
        borderWidth: actionable ? 2 : 1,
        onTap: actionable ? () => _open(context) : null,
        child: Row(
          children: [
            IconTile(m.status == MatStatus.held ? Symbols.gpp_maybe_rounded : Symbols.inventory_2_rounded, size: 42, bg: bg, fg: fg),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: dj(14.5, weight: 750)),
                  Text(sub, style: dj(12.5, color: DJ.mute, height: 1.35)),
                ],
              ),
            ),
            SizedBox(width: 8),
            actionable
                ? Text(tag, style: dj(13.5, weight: 750, color: tone == 'red' ? DJ.red : DJ.teal))
                : Pill(tag, tone: tone == 'red' ? PillTone.red : PillTone.teal),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showDjSheet(
      context,
      builder: (ctx) {
        final store = ctx.watch<JobStore>();
        final m = store.job!.materials!;
        final a = artisanById(store.job!.artisanId!);
        switch (m.status) {
          case MatStatus.estimate:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Materials estimate', style: dj(20, weight: 800))),
                    Text(m.estId, style: djMono(12, color: DJ.mute)),
                  ],
                ),
                SizedBox(height: 4),
                Text('Review the list ${a.first} put together before anything is bought.', style: dj(13.5, color: DJ.mute)),
                const _Caption('Items'),
                _Items(m: m),
                MoneyRow('Materials', ghs(m.total), strong: true),
                const _Caption('Shop'),
                _Shops(m: m),
                _FeeBox(base: m.total, note: 'Charged only after the materials are delivered and confirmed.'),
                SizedBox(height: 14),
                DjButton(
                  'Approve estimate',
                  onPressed: () {
                    store.approveMaterials();
                    Navigator.pop(ctx);
                  },
                ),
                SizedBox(height: 8),
                DjButton('Request a change', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx)),
              ],
            );
          case MatStatus.variance:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Price change to approve', style: dj(20, weight: 800)),
                SizedBox(height: 4),
                Text('The shop price is higher than you approved. ${a.first} can’t buy until you decide.', style: dj(13.5, color: DJ.mute)),
                SizedBox(height: 12),
                DjCard(
                  color: DJ.redSoft,
                  border: Colors.transparent,
                  child: Column(
                    children: [
                      MoneyRow('You approved', ghs(m.total)),
                      MoneyRow('Shop price today', ghs(m.revised!)),
                      MoneyRow('Difference', '+${ghs(m.revised! - m.total)}', strong: true),
                    ],
                  ),
                ),
                _FeeBox(base: m.revised!, note: 'Recalculated on the new figure (was ${ghs(matFee(m.total))}).'),
                SizedBox(height: 14),
                DjButton(
                  'Approve ${ghs(r2(m.revised! + matFee(m.revised!)))}',
                  onPressed: () {
                    store.approveVariance();
                    Navigator.pop(ctx);
                  },
                ),
                SizedBox(height: 8),
                DjButton(
                  'Decline · keep ${ghs(m.total)}',
                  variant: BtnVariant.ghost,
                  onPressed: () {
                    store.declineVariance();
                    Navigator.pop(ctx);
                  },
                ),
              ],
            );
          case MatStatus.confirmed:
            return _PayMaterials(
              m: m,
              first: a.first,
              onPaid: () {
                store.payMaterials();
                Navigator.pop(ctx);
              },
            );
          default:
            return SizedBox.shrink();
        }
      },
    );
  }
}

class _PayMaterials extends StatefulWidget {
  const _PayMaterials({required this.m, required this.first, required this.onPaid});
  final Materials m;
  final String first;
  final VoidCallback onPaid;
  @override
  State<_PayMaterials> createState() => _PayMaterialsState();
}

class _PayMaterialsState extends State<_PayMaterials> {
  bool _paying = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pay for materials', style: dj(20, weight: 800)),
        SizedBox(height: 4),
        Text('${widget.first} confirmed the items match your estimate.', style: dj(13.5, color: DJ.mute)),
        SizedBox(height: 12),
        DjCard(
          color: DJ.tealSoft,
          border: Colors.transparent,
          child: Column(
            children: [
              for (final c in ['Matches the approved list', 'Genuine goods', 'Bought from a verified shop', 'Photos of invoice & delivery'])
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(Symbols.check_circle_rounded, fill: 1, size: 18, color: DJ.teal),
                      SizedBox(width: 8),
                      Text(c, style: dj(13.5, weight: 600, color: DJ.teal)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const _Caption('Items'),
        _Items(m: m),
        MoneyRow('Materials', ghs(m.total)),
        MoneyRow('Protection fee (2.5%)', ghs(matFee(m.total)), muted: true),
        DashedDivider(),
        MoneyRow('Total to pay', ghs(matDue(m)), strong: true),
        SizedBox(height: 14),
        if (_paying)
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Spinner(size: 18, color: DJ.goldDeep),
                SizedBox(width: 10),
                Expanded(child: Text('MoMo prompt sent…', style: dj(14))),
                DjButton('Simulate approved', height: 38, expand: false, onPressed: widget.onPaid),
              ],
            ),
          )
        else
          DjButton('Pay ${ghs(matDue(m))} by MoMo', onPressed: () => setState(() => _paying = true)),
      ],
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 16, bottom: 6),
    child: Text(text.toUpperCase(), style: dj(12, weight: 800, color: DJ.mute, spacing: .08)),
  );
}

class _Items extends StatelessWidget {
  const _Items({required this.m});
  final Materials m;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final it in m.items)
        Builder(
          builder: (_) {
            final p = productById(it.productId);
            return Container(
              padding: EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: DJ.line)),
              ),
              child: Row(
                children: [
                  IconTile(p.icon, size: 34, radius: 10, bg: DJ.sand, fg: DJ.mute),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: dj(13.5, weight: 650)),
                        Text(shops[p.shop]!.name, style: dj(12, color: DJ.mute)),
                      ],
                    ),
                  ),
                  Text('×${it.qty}', style: dj(13.5, color: DJ.mute)),
                  SizedBox(width: 12),
                  SizedBox(
                    width: 54,
                    child: Text('₵${p.price * it.qty}', textAlign: TextAlign.right, style: dj(13.5, weight: 700)),
                  ),
                ],
              ),
            );
          },
        ),
    ],
  );
}

class _Shops extends StatelessWidget {
  const _Shops({required this.m});
  final Materials m;
  @override
  Widget build(BuildContext context) {
    final ids = m.items.map((it) => productById(it.productId).shop).toSet();
    return Column(
      children: [
        for (final s in ids)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Icon(Symbols.storefront_rounded, size: 17, color: DJ.teal),
                SizedBox(width: 8),
                Expanded(child: Text(shops[s]!.name, style: dj(13, weight: 600))),
                Pill('✓ Verified'),
              ],
            ),
          ),
      ],
    );
  }
}

class _FeeBox extends StatelessWidget {
  const _FeeBox({required this.base, required this.note});
  final double base;
  final String note;
  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.only(top: 14),
    padding: EdgeInsets.all(12),
    decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Symbols.shield_rounded, size: 18, color: DJ.goldDeep, fill: 1),
        SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: dj(13, color: Color(0xFF5A400C), height: 1.4),
              children: [
                TextSpan(
                  text: '2.5% protection fee · ${ghs(matFee(base))}. ',
                  style: dj(13, weight: 750, color: Color(0xFF5A400C)),
                ),
                TextSpan(text: note),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
