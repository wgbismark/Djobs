import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:provider/provider.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';

class WelcomeScreen extends StatelessWidget {
  WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: DJ.heroA,
        body: Stack(
          children: [
            // Hero photo (assets/images/hero/welcome.jpg) fading into navy.
            Positioned.fill(
              bottom: null,
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .62,
                child: ShaderMask(
                  shaderCallback: (r) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, .55, 1],
                  ).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: SmartImage(Img.welcomeHero, alignment: Alignment(0, -.3), fallback: SizedBox.shrink()),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [DJ.heroA.withValues(alpha: .35), DJ.heroA.withValues(alpha: .1), DJ.heroA.withValues(alpha: .85), DJ.heroA],
                    stops: [0, .3, .55, .7],
                  ),
                ),
              ),
            ),
            // Ghost mark
            Positioned(
              right: -110,
              top: 80,
              child: DjMark(size: 420, fg: Colors.white, accent: Colors.white, opacity: .07),
            ),
            LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(26, pad.top + 30, 26, pad.bottom + 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (box.maxHeight - pad.top - pad.bottom - 46).clamp(0.0, double.infinity)),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DjLogo(size: 38, dark: true),
                        Spacer(),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final t in ['Plumbing', 'Electrical', 'Cleaning', 'Handyman', 'Tiling'])
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  color: DJ.ink.withValues(alpha: .6),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: DJ.cream.withValues(alpha: .18)),
                                ),
                                child: Text(t, style: dj(12.5, weight: 650, color: DJ.cream)),
                              ),
                          ],
                        ),
                        SizedBox(height: 22),
                        Text('Trusted help for every home job.', style: djDisplay(40, color: DJ.cream, weight: 850, width: 108, height: 1.02)),
                        SizedBox(height: 16),
                        Text(
                          'Show the problem, compare estimates from verified artisans, and pay safely by mobile money.',
                          style: dj(16.5, color: DJ.cream.withValues(alpha: .78), height: 1.5),
                        ),
                        SizedBox(height: 22),
                        Row(
                          children: [
                            Icon(Symbols.verified_rounded, fill: 1, size: 18, color: DJ.gold),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text('Every artisan is ID-checked and reviewed', style: dj(13, weight: 600, color: DJ.gold)),
                            ),
                          ],
                        ),
                        SizedBox(height: 26),
                        DjButton(
                          'Get started',
                          variant: BtnVariant.gold,
                          onPressed: () => _signIn(context),
                        ),
                        SizedBox(height: 10),
                        DjButton(
                          'I already have an account',
                          variant: BtnVariant.secondaryDark,
                          onPressed: () => _signIn(context),
                        ),
                        SizedBox(height: 14),
                        Center(
                          child: Tap(
                            onTap: () => _artisanSheet(context),
                            child: Padding(
                              padding: EdgeInsets.all(6),
                              child: Text.rich(
                                TextSpan(
                                  style: dj(14, weight: 600, color: DJ.cream.withValues(alpha: .7)),
                                  children: [
                                    TextSpan(text: 'I’m an artisan  '),
                                    TextSpan(
                                      text: 'Switch to artisan →',
                                      style: dj(14, weight: 700, color: DJ.cream),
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _signIn(BuildContext context) => openSignIn(
    context,
    lead: 'Book trusted, ID-checked artisans near you.',
    enter: enterCustomer,
    demo: () async => context.read<AuthStore>().google(),
    demoLabel: 'Look around as Ama',
  );

  void _artisanSheet(BuildContext context) {
    showDjSheet(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(Symbols.engineering_rounded, size: 56, radius: 18, bg: DJ.goldSoft, fg: DJ.goldDeep),
          SizedBox(height: 14),
          Text('Grow your work with D-JOBS', style: djDisplay(22)),
          SizedBox(height: 8),
          Text(
            'Switch to the artisan side of D-JOBS to get verified, receive job requests, send estimates and get paid to MoMo.',
            style: dj(14.5, color: DJ.mute, height: 1.5),
          ),
          SizedBox(height: 20),
          DjButton(
            'Switch to artisan',
            icon: Symbols.engineering_rounded,
            onPressed: () {
              Navigator.pop(ctx);
              context.read<RoleStore>().set(AppRole.artisan);
            },
          ),
        ],
      ),
    );
  }
}
