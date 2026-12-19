import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:provider/provider.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/ui.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final k = artisanById('kwame');
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: DJ.ink,
        body: Stack(
          children: [
            // Soft gold + teal glows.
            Positioned(top: -120, right: -80, child: _Glow(color: DJ.gold.withValues(alpha: .22), size: 340)),
            Positioned(top: 160, left: -140, child: _Glow(color: DJ.brandTeal.withValues(alpha: .35), size: 360)),
            LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, pad.top + 24, 24, pad.bottom + 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (box.maxHeight - pad.top - pad.bottom - 40).clamp(0.0, double.infinity)),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            DjLogo(size: 34, dark: true),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(8)),
                              child: Text('ARTISAN', style: dj(11, weight: 850, color: DJ.ink, spacing: .14)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),
                        // Tilted professional card preview.
                        Center(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 1100),
                            curve: Curves.easeOutBack,
                            builder: (_, v, c) => Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, .0012)
                                ..rotateZ(-.08 * v)
                                ..rotateX(.25 * (1 - v))
                                ..scaleByDouble(.85 + .15 * v, .85 + .15 * v, 1, 1),
                              child: Opacity(opacity: v.clamp(0, 1), child: c),
                            ),
                            child: SizedBox(
                              width: 320,
                              child: ProCard(id: k.id, name: k.name, initials: k.initials, trade: k.trade, regId: k.regId, tone: k.tone),
                            ),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(height: 36),
                        Text('Grow your work\nwith D-JOBS.', style: djDisplay(40, color: DJ.cream, weight: 870, width: 108, height: 1.02)),
                        const SizedBox(height: 14),
                        Text(
                          'Get verified once, receive jobs near you, send estimates, and get paid straight to MoMo.',
                          style: dj(16, color: DJ.cream.withValues(alpha: .75), height: 1.5),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (i, t) in [
                              (Symbols.verified_rounded, 'Verified card'),
                              (Symbols.payments_rounded, 'Paid to MoMo'),
                              (Symbols.school_rounded, 'NVTI courses'),
                            ])
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: DJ.cream.withValues(alpha: .08),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: DJ.cream.withValues(alpha: .12)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(i, size: 16, fill: 1, color: DJ.gold),
                                    const SizedBox(width: 6),
                                    Text(t, style: dj(12.5, weight: 650, color: DJ.cream)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        DjButton(
                          'Join as an artisan',
                          variant: BtnVariant.gold,
                          onPressed: () => _signIn(context),
                        ),
                        const SizedBox(height: 10),
                        DjButton(
                          'I already have an account',
                          variant: BtnVariant.secondaryDark,
                          onPressed: () => _signIn(context),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Tap(
                            onTap: () => context.read<RoleStore>().set(AppRole.customer),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text.rich(
                                TextSpan(
                                  style: dj(14, weight: 600, color: DJ.cream.withValues(alpha: .7)),
                                  children: [
                                    const TextSpan(text: 'Need a job done?  '),
                                    TextSpan(text: 'Switch to customer →', style: dj(14, weight: 700, color: DJ.cream)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _signIn(BuildContext context) => openSignIn(
  context,
  lead: 'Get verified once and receive jobs near you.',
  enter: enterArtisan,
  demo: () => context.read<SessionStore>().signIn('kwame@djobs.gh', 'password'),
  demoLabel: 'Look around as Kwame',
);

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}
