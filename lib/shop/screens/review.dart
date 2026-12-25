import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/state/shop_store.dart';

/// Waiting for two different staff to verify the shop.
class ShopReviewScreen extends StatefulWidget {
  const ShopReviewScreen({super.key});

  @override
  State<ShopReviewScreen> createState() => _ShopReviewScreenState();
}

class _ShopReviewScreenState extends State<ShopReviewScreen> {
  bool _refreshing = false;
  String? _error;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    final err = await context.read<ShopStore>().reload(context.read<DjobsApi>());
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      _error = err;
    });
  }

  static const _steps = [
    ('Application received', 'Your documents are with us.'),
    ('First check', 'A D-JOBS officer checks your documents.'),
    ('Second check', 'A different person confirms, and you get your shop code.'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ShopStore>();
    final done = s.stage == ShopStage.submitted ? 1 : 2;
    final p = s.profile;
    final refused = s.live && (p.status == 'rejected' || p.verification == 'rejected');
    final suspended = s.live && p.status == 'suspended';
    final asked = s.live && p.verification == 'info_requested';
    final title = suspended
        ? 'Shop paused'
        : refused
        ? 'Not approved'
        : asked
        ? 'One more thing is needed'
        : 'Application sent';
    final sub = suspended || refused || asked
        ? (p.reason ?? 'Contact D-JOBS support to know more.')
        : 'We’ll text you as soon as ${p.name} can start selling.';
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
                children: [
                  Center(
                    child: suspended || refused || asked
                        ? PopIn(
                            child: IconTile(
                              asked ? Symbols.edit_note_rounded : Symbols.block_rounded,
                              size: 110,
                              radius: 36,
                              bg: asked ? DJ.goldSoft : DJ.redSoft,
                              fg: asked ? DJ.goldDeep : DJ.red,
                            ),
                          )
                        : const SuccessMark(size: 140),
                  ),
                  const SizedBox(height: 14),
                  Text(title, textAlign: TextAlign.center, style: djDisplay(30)),
                  const SizedBox(height: 8),
                  Text(
                    sub,
                    textAlign: TextAlign.center,
                    style: dj(15.5, color: DJ.mute, height: 1.5),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    ErrorBanner(_error!),
                  ],
                  const SizedBox(height: 32),
                  for (final (i, st) in _steps.indexed)
                    Reveal(
                      index: i + 2,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 450),
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i < done ? DJ.teal : (i == done ? DJ.goldSoft : DJ.sand),
                                  ),
                                  child: Center(
                                    child: i < done
                                        ? PopIn(child: const Icon(Symbols.check_rounded, color: Colors.white, size: 20, weight: 700))
                                        : (i == done ? PulseDot() : const SizedBox()),
                                  ),
                                ),
                                if (i < 2)
                                  Expanded(
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 600),
                                      width: 3,
                                      margin: const EdgeInsets.symmetric(vertical: 4),
                                      decoration: BoxDecoration(color: i < done - 1 ? DJ.teal : DJ.sand, borderRadius: BorderRadius.circular(2)),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 5, bottom: 22),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(st.$1, style: dj(15.5, weight: 750, color: i <= done ? DJ.navy : DJ.faint)),
                                    Text(st.$2, style: dj(13.5, color: DJ.mute, height: 1.45)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            FooterBar(
              child: Column(
                children: [
                  if (s.live)
                    DjButton(
                      'Refresh status',
                      icon: Symbols.refresh_rounded,
                      variant: BtnVariant.gold,
                      loading: _refreshing,
                      onPressed: _refreshing ? null : _refresh,
                    )
                  else
                    DjButton(
                      done == 1 ? 'Demo: pass the first check' : 'Demo: pass the second check',
                      variant: BtnVariant.gold,
                      onPressed: s.simApprove,
                    ),
                  const SizedBox(height: 8),
                  DjButton('Use D-JOBS as someone else', variant: BtnVariant.ghost, height: 46, onPressed: () => context.read<RoleStore>().clear()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
