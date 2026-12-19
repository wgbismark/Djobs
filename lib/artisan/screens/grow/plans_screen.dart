import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/plan_card.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Artisan Pro and Market Pro (API: GET /plans).
class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Plans', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  for (final (i, p) in ArtisanPlan.values.indexed)
                    Reveal(
                      index: i,
                      child: PlanCard(
                        title: p.label,
                        fee: p.fee,
                        benefits: p.benefits,
                        selected: w.plans.contains(p),
                        footer: !w.plans.contains(p)
                            ? DjButton('Start ${p.label}', onPressed: () => _start(context, w, p))
                            : DjButton(
                                w.ending.contains(p) ? 'Keep ${p.label}' : 'Stop at the end of the month',
                                variant: w.ending.contains(p) ? BtnVariant.primary : BtnVariant.ghost,
                                height: 48,
                                onPressed: () => w.togglePlanEnding(p),
                              ),
                      ),
                    ),
                  Text('Paid from your wallet each month.', style: dj(14, color: DJ.mute, height: 1.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _start(BuildContext context, WorkStore w, ArtisanPlan p) {
    final ok = w.startPlan(p);
    if (ok) HapticFeedback.mediumImpact();
    showDjSheet(
      context,
      builder: (ctx) => Column(
        children: [
          if (ok) const SuccessMark(size: 150),
          const SizedBox(height: 8),
          Text(ok ? '${p.label} is on' : 'Not enough in your wallet', style: djDisplay(26)),
          const SizedBox(height: 8),
          Text(
            ok ? '₵${p.fee} came from your wallet.' : 'You need ₵${p.fee} in your wallet to start ${p.label}.',
            textAlign: TextAlign.center,
            style: dj(15, color: DJ.mute, height: 1.5),
          ),
          const SizedBox(height: 22),
          DjButton(ok ? 'Done' : 'Close', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }
}
