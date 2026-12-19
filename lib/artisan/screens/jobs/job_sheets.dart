import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Own transport is a button on the card; this books a partner ride.
void showRideSheet(BuildContext context) {
  showDjSheet(
    context,
    builder: (ctx) {
      Ride? pick = rides.first;
      return StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Book a partner ride', style: dj(20, weight: 800)),
            const SizedBox(height: 6),
            Text(
              'The fare is charged to your wallet. If the customer cancels after you set off, the call-out fee covers it.',
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 14),
            for (final r in rides)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DjCard(
                  padding: const EdgeInsets.all(14),
                  border: pick == r ? DJ.navy : null,
                  borderWidth: pick == r ? 2 : 1,
                  onTap: () => set(() => pick = r),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: r.tone, borderRadius: BorderRadius.circular(12)),
                        child: Icon(r.name.contains('okada') ? Symbols.two_wheeler_rounded : Symbols.local_taxi_rounded, color: Colors.white, fill: 1),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.name, style: dj(15, weight: 750)),
                            Text('${r.eta} away', style: dj(12.5, color: DJ.mute)),
                          ],
                        ),
                      ),
                      Text(cedi(r.fare), style: dj(16, weight: 850)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            DjButton(
              'Book ${pick!.name} · ${cedi(pick!.fare)}',
              icon: Symbols.local_taxi_rounded,
              onPressed: () {
                final m = ScaffoldMessenger.of(ctx);
                ctx.read<WorkStore>().setOff(ride: pick).then((e) => e == null ? null : m.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e))));
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      );
    },
  );
}

void showFeeSheet(BuildContext context, ArtJob j) {
  final fee = TextEditingController(text: '${j.finalFee + 80}');
  final reason = TextEditingController(text: 'The trap joint is cracked and a 1 m section of waste pipe needs replacing. Extra hour of work.');
  showDjSheet(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final f = int.tryParse(fee.text) ?? 0;
        final ok = f > 0 && reason.text.trim().length >= 10;
        final diff = f - j.finalFee;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Update the fee', style: dj(20, weight: 800)),
            const SizedBox(height: 6),
            Text(
              '${j.customerCap} must approve before you start. If they decline, the job is cancelled and you get a call-out fee.',
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 16),
            DjField(
              label: 'New fee (₵)',
              helper: 'Was ₵${j.finalFee}${f > 0 ? ' · ${diff >= 0 ? '+' : ''}₵$diff' : ''}',
              child: DjInput(
                controller: fee,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                prefixIcon: Symbols.payments_rounded,
                onChanged: (_) => set(() {}),
              ),
            ),
            DjField(
              label: 'Reason the customer will see',
              helper: 'At least 10 characters.',
              child: DjInput(controller: reason, maxLines: 3, minLines: 2, onChanged: (_) => set(() {})),
            ),
            DjButton(
              'Send fee update',
              icon: Symbols.send_rounded,
              onPressed: ok
                  ? () {
                      final m = ScaffoldMessenger.of(ctx);
                      ctx.read<WorkStore>().proposeFee(f, reason.text.trim()).then((e) => e == null ? null : m.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e))));
                      Navigator.pop(ctx);
                    }
                  : null,
            ),
          ],
        );
      },
    ),
  );
}

/// MP-05: invoice number, shop registry code, till total, invoice photo.
void showPurchaseSheet(BuildContext context) {
  final w = context.read<WorkStore>();
  final m = w.job!.materials!;
  final shop = w.materialShops.first;
  final invoice = TextEditingController(text: 'INV-${20250 + m.items.length * 7}');
  final code = TextEditingController(text: shopCodes[shop]);
  final till = TextEditingController(text: m.total.toStringAsFixed(0));
  var photo = false;
  var scenario = 0;
  showDjSheet(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void use(int s) => set(() {
          scenario = s;
          till.text = (s == 1 ? m.total * 1.18 : m.total).toStringAsFixed(0);
          code.text = s == 2 ? 'XXX-0000' : shopCodes[shop]!;
        });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Capture purchase', style: dj(20, weight: 800)),
            const SizedBox(height: 4),
            Text('${shops[shop]!.name} · approved ${ghs(m.total)}', style: dj(13.5, color: DJ.mute)),
            const SizedBox(height: 12),
            Text('DEMO SCENARIO', style: dj(11.5, weight: 800, color: DJ.teal, spacing: .08)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                DjChip('As approved', active: scenario == 0, onTap: () => use(0)),
                DjChip('Price went up', active: scenario == 1, onTap: () => use(1)),
                DjChip('Wrong shop code', active: scenario == 2, onTap: () => use(2)),
              ],
            ),
            const SizedBox(height: 14),
            DjField(
              label: 'Invoice number',
              child: DjInput(controller: invoice, mono: true),
            ),
            DjField(
              label: 'Shop registry code (printed on invoice)',
              child: DjInput(controller: code, mono: true, textCapitalization: TextCapitalization.characters),
            ),
            DjField(
              label: 'Till total (₵)',
              helper: 'More than 10% or ₵100 above the approved amount needs the customer’s approval.',
              child: DjInput(controller: till, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
            ),
            Tap(
              onTap: () => set(() => photo = true),
              child: Container(
                height: 64,
                decoration: BoxDecoration(color: photo ? DJ.tealSoft : DJ.sand, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(photo ? Symbols.check_circle_rounded : Symbols.photo_camera_rounded, fill: photo ? 1 : 0, color: photo ? DJ.teal : DJ.mute),
                    const SizedBox(width: 8),
                    Text(photo ? 'Invoice photo added' : 'Take invoice photo', style: dj(14.5, weight: 700, color: photo ? DJ.teal : DJ.mute)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            DjButton(
              'Save purchase',
              onPressed: photo && invoice.text.isNotEmpty && code.text.isNotEmpty
                  ? () {
                      final blocked = ctx.read<WorkStore>().capturePurchase(
                        invoice: invoice.text,
                        code: code.text,
                        till: double.tryParse(till.text) ?? m.total,
                      );
                      Navigator.pop(ctx);
                      if (blocked) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text('Price is above the approved amount. ${w.job!.customerFirst} must approve before you buy.'),
                          ),
                        );
                      }
                    }
                  : null,
            ),
          ],
        );
      },
    ),
  );
}

/// MP-06: recipient, place, time, proof photo.
void showDeliverySheet(BuildContext context) {
  final w = context.read<WorkStore>();
  final recipient = TextEditingController(text: w.job!.customer);
  var photo = false;
  showDjSheet(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Record delivery', style: dj(20, weight: 800)),
          const SizedBox(height: 6),
          Text('Still no charge to the customer. Payment opens after you confirm the items.', style: dj(14, color: DJ.mute, height: 1.45)),
          const SizedBox(height: 14),
          DjField(
            label: 'Received by',
            child: DjInput(controller: recipient, prefixIcon: Symbols.person_rounded),
          ),
          DjCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(Symbols.location_on_rounded, color: DJ.teal, fill: 1),
                const SizedBox(width: 10),
                Expanded(child: Text(w.job!.address, style: dj(14, weight: 600))),
                Text(TimeOfDay.now().format(ctx), style: dj(13, color: DJ.mute)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Tap(
            onTap: () => set(() => photo = true),
            child: Container(
              height: 64,
              decoration: BoxDecoration(color: photo ? DJ.tealSoft : DJ.sand, borderRadius: BorderRadius.circular(14)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(photo ? Symbols.check_circle_rounded : Symbols.photo_camera_rounded, fill: photo ? 1 : 0, color: photo ? DJ.teal : DJ.mute),
                  const SizedBox(width: 8),
                  Text(photo ? 'Proof photo added' : 'Take proof-of-delivery photo', style: dj(14.5, weight: 700, color: photo ? DJ.teal : DJ.mute)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          DjButton(
            'Save delivery',
            onPressed: photo
                ? () {
                    ctx.read<WorkStore>().recordDelivery();
                    Navigator.pop(ctx);
                  }
                : null,
          ),
        ],
      ),
    ),
  );
}

/// MP-07/08: the four attestations before the customer can pay.
void showAttestSheet(BuildContext context) {
  final checks = [
    'Items match the approved list',
    'Goods are genuine and undamaged',
    'Bought from the named verified shop',
    'Invoice & delivery photos are clear',
  ];
  final on = List.filled(checks.length, false);
  showDjSheet(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Confirm materials', style: dj(20, weight: 800)),
          const SizedBox(height: 6),
          Text('Only after you confirm does the customer see “Pay”.', style: dj(14, color: DJ.mute)),
          const SizedBox(height: 12),
          for (var i = 0; i < checks.length; i++)
            Tap(
              onTap: () => set(() => on[i] = !on[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: on[i] ? DJ.teal : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: on[i] ? DJ.teal : DJ.faint, width: 2),
                      ),
                      child: on[i] ? Icon(Symbols.check_rounded, size: 18, color: Colors.white, weight: 700) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(checks[i], style: dj(15, weight: 600))),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          DjButton(
            'Confirm & request payment',
            icon: Symbols.verified_rounded,
            onPressed: on.every((x) => x)
                ? () {
                    ctx.read<WorkStore>().confirmMaterials();
                    Navigator.pop(ctx);
                  }
                : null,
          ),
        ],
      ),
    ),
  );
}

/// SIM: plays the customer until the backend connects both apps.
void showSimPanel(BuildContext context) {
  showDjSheet(
    context,
    builder: (ctx) {
      final w = ctx.watch<WorkStore>();
      final j = w.job;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(Symbols.science_rounded, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Demo: customer side', style: dj(18, weight: 800)),
                    Text('Removed when the backend connects both apps.', style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text('Customer declines my fee update', style: dj(14, weight: 600))),
              Switch.adaptive(
                value: w.simCustomerDeclinesFee,
                onChanged: (v) => w.setSim(declineFee: v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DjButton(
            'Customer cancels now',
            variant: BtnVariant.danger,
            onPressed: j != null && const [ArtStatus.onWay, ArtStatus.arrived, ArtStatus.revision].contains(j.status)
                ? () {
                    w.simCustomerCancels();
                    Navigator.pop(ctx);
                  }
                : null,
          ),
          const SizedBox(height: 10),
          DjButton(
            'Send me a new request',
            variant: BtnVariant.secondary,
            onPressed: j == null
                ? () {
                    w.setOnline(true);
                    Navigator.pop(ctx);
                  }
                : null,
          ),
        ],
      );
    },
  );
}
