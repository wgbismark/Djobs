import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/payment/payment_screen.dart';
import 'package:djobs/customer/screens/request/request_screen.dart';

String categoryForTrade(String trade) {
  final t = trade.toLowerCase();
  if (t.contains('plumb')) return 'plumbing';
  if (t.contains('electric')) return 'electrical';
  if (t.contains('clean')) return 'cleaning';
  if (t.contains('mason') || t.contains('til')) return 'tiling';
  return 'handyman';
}

const _reviews = [
  ('Akosua B.', 5, '2 weeks ago', 'Came on time, explained the problem from my video before arriving. Very neat work.'),
  ('Nii O.', 5, '1 month ago', 'Fair price and no surprises. The fee update was clearly explained and I approved it in the app.'),
  ('Esi K.', 4, '2 months ago', 'Good job overall. Had to come back once to tighten a joint but did it free of charge.'),
];

/// Artisan profile. With [browse] it is opened from Home (no estimate yet).
class ArtisanProfileScreen extends StatelessWidget {
  ArtisanProfileScreen({super.key, this.browse = false});
  final bool browse;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final a = artisanById(store.pickedArtisan ?? 'kwame');
    final bid = browse ? null : store.job?.bids.where((b) => b.artisanId == a.id).firstOrNull;
    final h = MediaQuery.sizeOf(context).height;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverAppBar(
                    expandedHeight: (h * .48).clamp(320, 440),
                    pinned: true,
                    stretch: true,
                    backgroundColor: DJ.brandNavy,
                    surfaceTintColor: Colors.transparent,
                    leading: Padding(
                      padding: EdgeInsets.all(6),
                      child: IconBtn(Symbols.arrow_back_rounded, bg: DJ.ink.withValues(alpha: .45), color: DJ.cream, onTap: () => Navigator.pop(context)),
                    ),
                    actions: [
                      Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: IconBtn(Symbols.favorite_rounded, bg: DJ.ink.withValues(alpha: .45), color: DJ.cream, onTap: () {}),
                      ),
                    ],
                    title: Text(a.name, style: dj(17, weight: 750, color: DJ.cream)),
                    flexibleSpace: LayoutBuilder(
                      builder: (context, c) {
                        final top = MediaQuery.of(context).padding.top + kToolbarHeight;
                        final collapsed = c.maxHeight <= top + 10;
                        return FlexibleSpaceBar(
                          stretchModes: [StretchMode.zoomBackground],
                          background: Stack(
                            fit: StackFit.expand,
                            children: [
                              Hero(
                                tag: 'artisan-photo-${a.id}',
                                child: SmartImage(
                                  Img.person(a.id),
                                  alignment: Alignment(0, -.35),
                                  fallback: Container(
                                    color: a.tone,
                                    alignment: Alignment.center,
                                    child: Text(a.initials, style: dj(72, weight: 800, color: DJ.cream)),
                                  ),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [Color(0x660A2430), Color(0x000A2430), Color(0x330E3242), Color(0xF20E3242)],
                                    stops: [0, .25, .55, 1],
                                  ),
                                ),
                              ),
                              AnimatedOpacity(
                                opacity: collapsed ? 0 : 1,
                                duration: Duration(milliseconds: 150),
                                child: Align(
                                  alignment: Alignment.bottomLeft,
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(20, 0, 20, 22),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        VerifiedPill(label: 'D-JOBS Verified', dark: true),
                                        SizedBox(height: 10),
                                        Text(a.name, style: djDisplay(32, color: DJ.cream, weight: 850)),
                                        SizedBox(height: 4),
                                        Text('${a.trade} · ${a.area} · ${a.years} yrs experience', style: dj(14.5, color: DJ.cream.withValues(alpha: .82))),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Container(
                      color: DJ.brandNavy,
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 22),
                      child: Container(
                        decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          children: [
                            for (final (i, s) in [
                              ('★ ${a.rating}', 'rating'),
                              ('${a.jobs}', 'jobs done'),
                              ('98%', 'on time'),
                              ('${a.years} yrs', 'experience'),
                            ].indexed)
                              Expanded(
                                child: Container(
                                  padding: EdgeInsets.symmetric(vertical: 13),
                                  decoration: BoxDecoration(
                                    border: i > 0 ? Border(left: BorderSide(color: DJ.cream.withValues(alpha: .12))) : null,
                                  ),
                                  child: Column(
                                    children: [
                                      Text(s.$1, style: dj(16.5, weight: 800, color: i == 0 ? DJ.gold : DJ.cream)),
                                      Text(s.$2, style: dj(11.5, color: DJ.cream.withValues(alpha: .65))),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (bid != null) ...[
                            SectionLabel('${a.first}’s estimate for your job'),
                            DjCard(
                              border: DJ.gold,
                              borderWidth: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text('₵${bid.estimate}', style: djDisplay(30, weight: 850))),
                                      Pill(bid.eta, tone: PillTone.teal),
                                    ],
                                  ),
                                  if (bid.note != null) ...[SizedBox(height: 10), Text('“${bid.note}”', style: dj(14.5, height: 1.5))],
                                ],
                              ),
                            ),
                          ],
                          SectionLabel('About'),
                          Text(a.bio, style: dj(15, height: 1.55)),
                          SectionLabel('Skills'),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in a.skills)
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.hairline()),
                                  child: Text(skillName(s), style: dj(13, weight: 650)),
                                ),
                            ],
                          ),
                          SectionLabel('Why you can trust them'),
                          DjCard(
                            child: Column(
                              children: [
                                for (final (i, row) in [
                                  (Symbols.badge_rounded, 'Identity verified', 'Ghana Card checked'),
                                  (
                                    Symbols.school_rounded,
                                    'Skills certified',
                                    a.nvti != null ? '${a.nvti} · via D-JOBS Academy' : 'Skills & references checked',
                                  ),
                                  (Symbols.reviews_rounded, 'Rated by customers', '${a.jobs} completed jobs'),
                                ].indexed)
                                  Container(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      border: i > 0 ? Border(top: BorderSide(color: DJ.line)) : null,
                                    ),
                                    child: Row(
                                      children: [
                                        IconTile(row.$1, size: 38),
                                        SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(row.$2, style: dj(14.5, weight: 700)),
                                              Text(row.$3, style: dj(12.5, color: DJ.mute)),
                                            ],
                                          ),
                                        ),
                                        Icon(Symbols.check_circle_rounded, fill: 1, size: 22, color: DJ.gold),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          SectionLabel(
                            'Reviews',
                            trailing: Text('★ ${a.rating} · ${a.jobs}', style: dj(13, weight: 700, color: DJ.teal)),
                          ),
                          for (final r in _reviews)
                            DjCard(
                              margin: EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(color: DJ.sand, shape: BoxShape.circle),
                                        child: Text(r.$1[0], style: dj(14, weight: 800, color: DJ.mute)),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(r.$1, style: dj(14, weight: 700)),
                                            Text(r.$3, style: dj(12, color: DJ.faint)),
                                          ],
                                        ),
                                      ),
                                      Stars(value: r.$2, size: 15),
                                    ],
                                  ),
                                  SizedBox(height: 8),
                                  Text(r.$4, style: dj(14, height: 1.45, color: DJ.navy.withValues(alpha: .85))),
                                ],
                              ),
                            ),
                          SectionLabel('Professional card'),
                          ProCard(id: a.id, name: a.name, initials: a.initials, trade: a.trade, regId: a.regId, tone: a.tone),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            FooterBar(
              child: browse
                  ? DjButton(
                      'Request ${a.first} for a job',
                      icon: Symbols.campaign_rounded,
                      onPressed: () {
                        context.read<JobStore>().startDraft(categoryForTrade(a.trade));
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => RequestScreen()));
                      },
                    )
                  : DjButton(
                      'Choose ${a.first} · estimate ₵${bid?.estimate ?? a.price}',
                      onPressed: bid == null || store.job?.status != JobStatus.open || store.paymentWaiting
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaymentScreen())),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
