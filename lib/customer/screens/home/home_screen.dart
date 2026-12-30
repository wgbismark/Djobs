import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/weather/weather_card.dart';
import 'package:djobs/customer/screens/home/hero_carousel.dart';
import 'package:djobs/customer/screens/home/nearby_now.dart';
import 'package:djobs/customer/screens/home/real_artisans.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/customer/screens/account/account_screen.dart' show editCustomerName;
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/account/notifications_sheet.dart';
import 'package:djobs/core/notifications/notifications.dart';
import 'package:djobs/customer/screens/estimates/artisan_profile_screen.dart';
import 'package:djobs/customer/screens/request/request_screen.dart';
import 'package:djobs/customer/screens/shell/job_router.dart';

/// Common problems → pre-filled request (category + description).
const _quickFixes = [
  (Symbols.water_drop_rounded, 'Leaking sink', 'plumbing', 'Kitchen sink is leaking under the cabinet.'),
  (Symbols.power_off_rounded, 'No power', 'electrical', 'Some sockets have no power and the breaker keeps tripping.'),
  (Symbols.ac_unit_rounded, 'AC not cooling', 'electrical', 'My split unit AC is not cooling.'),
  (Symbols.pest_control_rounded, 'Cockroaches', 'cleaning', 'Cockroaches everywhere in the kitchen.'),
  (Symbols.mop_rounded, 'Deep clean', 'cleaning', 'Deep cleaning for a 3-bedroom house.'),
  (Symbols.door_front_rounded, 'Door lock', 'handyman', 'Front door lock is broken and the key won’t turn.'),
  (Symbols.grid_on_rounded, 'Broken tiles', 'tiling', 'Some bathroom floor tiles are cracked and loose.'),
];

class HomeScreen extends StatefulWidget {
  HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _q = TextEditingController();

  void _start(String cat, {String? desc}) {
    context.read<JobStore>().startDraft(cat, desc: desc);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RequestScreen()));
  }

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 17
        ? 'Good afternoon'
        : 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final store = context.watch<JobStore>();
    final job = store.job;
    final q = _q.text.trim().toLowerCase();
    final searching = q.isNotEmpty;
    final filtered = categories.where((c) => '${c.name} ${c.desc}'.toLowerCase().contains(q)).toList();
    final top = [...artisans]..sort((a, b) => b.rating.compareTo(a.rating));

    final pad = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _collapsed && !DJ.isDark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Stack(
        children: [
          _homeList(context, auth, store, job, searching, filtered, top),
          // Frosted bar that fades in once the hero scrolls away (iOS style).
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: IgnorePointer(
              ignoring: !_collapsed,
              child: AnimatedOpacity(
                opacity: _collapsed ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      height: pad + 56,
                      padding: EdgeInsets.fromLTRB(20, pad, 12, 0),
                      decoration: BoxDecoration(
                        color: DJ.paper.withValues(alpha: .86),
                        border: Border(bottom: BorderSide(color: DJ.line)),
                      ),
                      child: Row(
                        children: [
                          DjLogo(size: 28),
                          const Spacer(),
                          IconBtn(
                            Symbols.search_rounded,
                            iconSize: 22,
                            onTap: () => _sc.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic),
                          ),
                          NotificationBell(
                            side: 'customer',
                            builder: (_, n) => BellBadge(
                              count: n,
                              child: IconBtn(Symbols.notifications_rounded, iconSize: 22, onTap: () => showNotifications(context)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  final _sc = ScrollController();
  int _tick = 0; // bumped by pull to refresh: rebuilds the live sections
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    // Signed in with no name at all: ask once, it's required.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final acc = context.read<AccountStore>();
      if (acc.user == null || !acc.nameRequired || !mounted) return;
      await editCustomerName(context, required: true);
    });
    _sc.addListener(() {
      final c = _sc.offset > 380;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Widget _homeList(BuildContext context, AuthStore auth, JobStore store, Job? job, bool searching, List<ServiceCategory> filtered, List<Artisan> top) {
    return RefreshIndicator(
      color: DJ.teal,
      edgeOffset: MediaQuery.of(context).padding.top + 60,
      onRefresh: () async {
        NearbyNow.clearCache();
        RealArtisans.clearCache();
        await refreshCustomer(context);
        if (mounted) setState(() => _tick++);
      },
      child: ListView(
      physics: AlwaysScrollableScrollPhysics(),
      controller: _sc,
      padding: EdgeInsets.only(bottom: 120),
      children: [
        HeroCarousel(
          greeting: (auth.user == null || auth.user!.name == 'D-JOBS customer') ? _greeting : '$_greeting, ${auth.user!.first}',
          area: auth.address?.area ?? 'Set address',
          unread: store.inbox.isNotEmpty || unreadOf(context, 'customer') > 0,

          search: _SearchBar(controller: _q, onChanged: () => setState(() {})),
          onBook: (cat) => _start(cat),
          onBell: () => showNotifications(context),
        ),
        SizedBox(height: 40),
        if (job != null && job.isLive)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: _ActiveRequestCard(job: job),
          ),
        if (!searching && auth.address != null && Weather.enabled)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 22),
            child: WeatherCard(address: auth.address, compact: true),
          ),
        if (searching) ...[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                for (final (i, c) in filtered.indexed)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Rise(
                      index: i,
                      child: _CategoryRow(c: c, onTap: () => _start(c.id)),
                    ),
                  ),
                if (filtered.isEmpty) _SoundsLike(query: _q.text, onTap: _start),
              ],
            ),
          ),
        ] else ...[
          const _SectionHead('Quick fixes', pad: 20),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 20),
              itemCount: _quickFixes.length,
              separatorBuilder: (_, _) => SizedBox(width: 8),
              itemBuilder: (_, i) {
                final f = _quickFixes[i];
                return Tap(
                  onTap: () => _start(f.$3, desc: f.$4),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(22), boxShadow: DJ.hairline()),
                    child: Row(
                      children: [
                        Icon(f.$1, size: 18, color: DJ.teal, fill: 1),
                        SizedBox(width: 6),
                        Text(f.$2, style: dj(14, weight: 650)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          _SectionHead('Services', pad: 20, trailing: '${categories.length} trades'),
          SizedBox(
            height: 214,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 20),
              itemCount: categories.length,
              separatorBuilder: (_, _) => SizedBox(width: 12),
              itemBuilder: (_, i) => Rise(
                index: i,
                child: _ServicePhotoCard(c: categories[i], onTap: () => _start(categories[i].id)),
              ),
            ),
          ),
          SizedBox(height: 22),
          Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: _TrustStats(real: context.watch<AccountStore>().user != null)),
          // Signed in: real counts from the server, never sample artisans.
          if (context.watch<AccountStore>().user != null) ...[
            if (auth.address?.lat != null && auth.address?.lng != null) ...[
              _SectionHead('Online near you now', pad: 20, trailing: 'Verified only'),
              NearbyNow(key: ValueKey('near$_tick'), lat: auth.address!.lat!, lng: auth.address!.lng!, onBook: _start),
            ],
            // Real artisans with their photos: those who priced or did this customer's jobs.
            RealArtisans(key: ValueKey('mine$_tick')),
          ] else ...[
          _SectionHead('Top-rated near you', pad: 20, trailing: 'All verified'),
          SizedBox(
            height: 236,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 20),
              itemCount: top.length,
              separatorBuilder: (_, _) => SizedBox(width: 12),
              itemBuilder: (_, i) => _ArtisanPortraitCard(a: top[i]),
            ),
          ),
          ],
          SizedBox(height: 22),
          Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: _EscrowBanner()),
          const _SectionHead('How D-JOBS works', pad: 20),
          Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: _HowItWorks()),
        ],
      ],
    ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Color(0x330A2430), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -8)],
      ),
      child: TextField(
        controller: controller,
        onChanged: (_) => onChanged(),
        style: dj(15.5),
        decoration: InputDecoration(
          filled: true,
          fillColor: DJ.white,
          hintText: 'Describe a problem or search a service',
          hintStyle: dj(15, color: DJ.faint),
          contentPadding: EdgeInsets.symmetric(vertical: 18),
          prefixIcon: Icon(Symbols.search_rounded, color: DJ.navy, size: 22),
          suffixIcon: controller.text.isEmpty
              ? Padding(
                  padding: EdgeInsets.all(8),
                  child: Container(
                    width: 40,
                    decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Symbols.mic_rounded, color: DJ.goldDeep, size: 20, fill: 1),
                  ),
                )
              : IconButton(
                  onPressed: () {
                    controller.clear();
                    onChanged();
                  },
                  icon: Icon(Symbols.close_rounded, size: 20, color: DJ.mute),
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, {this.pad = 0, this.trailing});
  final String title;
  final double pad;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 26, pad, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: Text(title, style: dj(19, weight: 800, width: 104, spacing: -.01))),
        if (trailing != null) Text(trailing!, style: dj(13, weight: 650, color: DJ.teal)),
      ],
    ),
  );
}

class _ServicePhotoCard extends StatelessWidget {
  const _ServicePhotoCard({required this.c, required this.onTap});
  final ServiceCategory c;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      child: Container(
        width: 156,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: DJ.navy),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            SmartImage(Img.category(c.id), fallback: Container(color: DJ.teal)),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000A2430), Color(0x330A2430), Color(0xE60A2430)],
                  stops: [0, .45, 1],
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: DJ.paper, borderRadius: BorderRadius.circular(12)),
                child: Icon(c.icon, size: 21, color: DJ.navy),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, style: dj(17, weight: 800, color: DJ.cream, height: 1.1)),
                  SizedBox(height: 4),
                  Text(
                    c.desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: dj(12, color: DJ.cream.withValues(alpha: .8), height: 1.3),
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

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.c, required this.onTap});
  final ServiceCategory c;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => DjCard(
    padding: EdgeInsets.all(10),
    onTap: onTap,
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 64, height: 64, child: SmartImage(Img.category(c.id), fallback: IconTile(c.icon, size: 64))),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.name, style: dj(15.5, weight: 750)),
              Text(c.desc, style: dj(12.5, color: DJ.mute)),
            ],
          ),
        ),
        Icon(Symbols.arrow_forward_rounded, color: DJ.teal),
      ],
    ),
  );
}

class _TrustStats extends StatelessWidget {
  const _TrustStats({this.real = false});
  /// Signed in: only things that are true for everyone, no sample figures.
  final bool real;
  @override
  Widget build(BuildContext context) {
    final stats = real
        ? [
            (Symbols.badge_rounded, 'ID', 'Checked', DJ.teal, DJ.tealSoft),
            (Symbols.payments_rounded, 'MoMo', 'In-app pay', DJ.goldDeep, DJ.goldSoft),
            (Symbols.lock_rounded, 'Escrow', 'Protected', DJ.teal, DJ.tealSoft),
          ]
        : [
      (Symbols.verified_rounded, '1,284', 'Verified artisans', DJ.teal, DJ.tealSoft),
      (Symbols.star_rounded, '4.8', 'Average rating', DJ.goldDeep, DJ.goldSoft),
      (Symbols.lock_rounded, '100%', 'Escrow protected', DJ.teal, DJ.tealSoft),
          ];
    return Row(
      children: [
        for (final (i, s) in stats.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.lift()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: s.$5, borderRadius: BorderRadius.circular(10)),
                    child: Icon(s.$1, size: 17, fill: 1, color: s.$4),
                  ),
                  const SizedBox(height: 10),
                  Text(s.$2, style: dj(20, weight: 800)),
                  Text(
                    s.$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: dj(11.5, weight: 550, color: DJ.mute),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ArtisanPortraitCard extends StatelessWidget {
  const _ArtisanPortraitCard({required this.a});
  final Artisan a;
  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () {
        context.read<JobStore>().pick(a.id);
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtisanProfileScreen(browse: true)));
      },
      child: Container(
        width: 150,
        decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.hairline()),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 150,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'artisan-photo-${a.id}',
                    child: SmartImage(
                      Img.person(a.id),
                      alignment: Alignment(0, -.4),
                      fallback: Container(
                        color: a.tone,
                        alignment: Alignment.center,
                        child: Text(a.initials, style: dj(40, weight: 800, color: DJ.paper)),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.star_rounded, size: 14, fill: 1, color: DJ.gold),
                          SizedBox(width: 2),
                          Text('${a.rating}', style: dj(12, weight: 800)),
                        ],
                      ),
                    ),
                  ),
                  Positioned(right: 8, top: 8, child: Icon(Symbols.verified_rounded, size: 22, fill: 1, color: DJ.gold)),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14.5, weight: 750)),
                  SizedBox(height: 2),
                  Text(a.trade, style: dj(12.5, weight: 600, color: DJ.teal)),
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Symbols.location_on_rounded, size: 13, color: DJ.faint),
                      SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          '${a.area} · ${a.jobs} jobs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: dj(11.5, color: DJ.mute),
                        ),
                      ),
                    ],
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

class _EscrowBanner extends StatelessWidget {
  const _EscrowBanner();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B07A), Color(0xFF0A7D57)]),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(right: -30, bottom: -40, child: Icon(Symbols.shield_rounded, size: 150, fill: 1, color: DJ.cream.withValues(alpha: .08))),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pay safely with MoMo', style: dj(18, weight: 800, color: DJ.cream)),
                    SizedBox(height: 6),
                    Text(
                      'Your money sits in escrow and is only released when you confirm the job is done.',
                      style: dj(13.5, color: DJ.cream.withValues(alpha: .85), height: 1.4),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12),
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(16)),
                child: Icon(Symbols.lock_rounded, color: DJ.ink, fill: 1, size: 26),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveRequestCard extends StatelessWidget {
  const _ActiveRequestCard({required this.job});
  final Job job;
  @override
  Widget build(BuildContext context) {
    final a = job.artisanId == null ? null : artisanById(job.artisanId!);
    return Rise(
      child: DjCard(
        color: DJ.heroA,
        border: Colors.transparent,
        onTap: () => openCurrentJob(context),
        child: Row(
          children: [
            if (a != null)
              PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 48)
            else
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .1), shape: BoxShape.circle),
                child: Icon(Symbols.request_quote_rounded, color: DJ.gold),
              ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PulseDot(size: 7),
                      SizedBox(width: 4),
                      Text('ACTIVE REQUEST', style: dj(12, weight: 700, color: DJ.gold, spacing: .06)),
                    ],
                  ),
                  SizedBox(height: 2),
                  Text(statusTitle(job), style: dj(15.5, weight: 700, color: DJ.cream)),
                  Text('${a != null ? '${a.name} · ' : ''}${categoryById(job.category).name}', style: dj(13, color: DJ.cream.withValues(alpha: .7))),
                ],
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: DJ.gold, shape: BoxShape.circle),
              child: Icon(Symbols.arrow_forward_rounded, color: DJ.ink, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _SoundsLike extends StatelessWidget {
  const _SoundsLike({required this.query, required this.onTap});
  final String query;
  final void Function(String cat, {String? desc}) onTap;
  @override
  Widget build(BuildContext context) {
    final m = matchJob(query);
    if (m.skills.isNotEmpty) {
      final cat = m.cat != null && m.cat != 'other' ? m.cat! : 'handyman';
      return Rise(
        child: DjCard(
          color: DJ.tealSoft,
          border: Colors.transparent,
          onTap: () => onTap(cat, desc: query),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Symbols.auto_awesome_rounded, size: 17, color: DJ.teal),
                  SizedBox(width: 6),
                  Text('SOUNDS LIKE', style: dj(12, weight: 800, color: DJ.teal, spacing: .08)),
                ],
              ),
              SizedBox(height: 6),
              Row(
                children: [
                  Flexible(child: Text(m.skills.first.name, style: dj(16, weight: 800))),
                  if (m.skills.first.pending) ...[SizedBox(width: 6), Pill('NEW', tone: PillTone.gold)],
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  for (final (i, p) in m.pros.take(4).indexed)
                    Transform.translate(
                      offset: Offset(-10.0 * i, 0),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: DJ.tealSoft, width: 2),
                        ),
                        child: PersonAvatar(id: p.artisan.id, initials: p.artisan.initials, tone: p.artisan.tone, size: 30),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      '${m.pros.length} matched artisan${m.pros.length == 1 ? '' : 's'} nearby · tap to describe the job',
                      style: dj(13, color: DJ.mute),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Rise(
      child: DjCard(
        onTap: () => onTap('handyman', desc: query),
        child: Row(
          children: [
            Illo(Img.illoNotSure, height: 56, icon: Symbols.help_rounded, tint: DJ.sand, iconColor: DJ.mute),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Not sure which service?', style: dj(15, weight: 750)),
                  SizedBox(height: 3),
                  Text('Describe “$query” and we’ll find the right artisan.', style: dj(13, color: DJ.mute)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();
  @override
  Widget build(BuildContext context) {
    const steps = [
      (Symbols.videocam_rounded, 'Show the problem', 'Record a short video or voice note.'),
      (Symbols.request_quote_rounded, 'Compare estimates', 'Verified artisans nearby send prices.'),
      (Symbols.lock_rounded, 'Pay into escrow', 'Released only when you confirm the job.'),
    ];
    return DjCard(
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
              child: Row(
                children: [
                  IconTile(steps[i].$1, size: 42, bg: i == 2 ? DJ.goldSoft : DJ.tealSoft, fg: i == 2 ? DJ.goldDeep : DJ.teal),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(steps[i].$2, style: dj(14.5, weight: 750)),
                        Text(steps[i].$3, style: dj(12.5, color: DJ.mute)),
                      ],
                    ),
                  ),
                  Text('0${i + 1}', style: djDisplay(22, color: DJ.line)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
