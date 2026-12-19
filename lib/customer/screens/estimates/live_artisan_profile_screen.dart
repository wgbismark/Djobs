import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/payment/payment_screen.dart';
import 'package:djobs/customer/state/job_store.dart';

/// A real artisan's profile, from GET /artisans/{id}/profile. Only customers they quoted
/// or worked for can open it. The photo link lasts 15 minutes, so it is never stored:
/// pulling down loads a fresh one.
class LiveArtisanProfileScreen extends StatefulWidget {
  const LiveArtisanProfileScreen({super.key, required this.artisanKey});

  /// 'live:{artisan id}', as used for their bid.
  final String artisanKey;

  @override
  State<LiveArtisanProfileScreen> createState() => _LiveArtisanProfileScreenState();
}

class _LiveArtisanProfileScreenState extends State<LiveArtisanProfileScreen> {
  Json? _p;
  String? _error;

  String get _id => widget.artisanKey.replaceFirst('live:', '');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<DjobsApi>().getArtisanProfile(_id);
      final p = (r['data'] as Json?) ?? r;
      if (!mounted) return;
      setState(() {
        _p = p;
        _error = null;
      });
      final url = p['photo_url'] as String?;
      if (url != null) livePhotos[widget.artisanKey] = url; // for the estimate cards, this session only
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 404 ? 'You can see an artisan’s profile once they’ve sent you an estimate.' : e.message);
    }
  }

  static int _n(Object? v) => ((v as num?) ?? 0).round();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final bid = store.job?.bids.where((b) => b.artisanId == widget.artisanKey).firstOrNull;
    final a = liveArtisans[widget.artisanKey];
    final p = _p;
    final name = '${p?['name'] ?? a?.name ?? 'Artisan'}';
    final first = name.split(' ').first;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: p == null
                  ? Center(
                      child: _error == null
                          ? Spinner()
                          : Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_error!, textAlign: TextAlign.center, style: dj(14.5, color: DJ.mute, height: 1.5)),
                                  const SizedBox(height: 14),
                                  DjButton('Try again', expand: false, onPressed: _load),
                                  DjButton('Back', expand: false, variant: BtnVariant.ghost, onPressed: () => Navigator.pop(context)),
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(
                      color: DJ.teal,
                      onRefresh: _load,
                      edgeOffset: MediaQuery.paddingOf(context).top,
                      child: CustomScrollView(
                        slivers: [
                          _Header(p: p, name: name, onBack: () => Navigator.pop(context)),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (bid != null) ...[
                                    SectionLabel('$first’s estimate for your job'),
                                    DjCard(
                                      border: DJ.gold,
                                      borderWidth: 2,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [Expanded(child: Text('₵${bid.estimate}', style: djDisplay(30, weight: 850))), Pill(bid.eta, tone: PillTone.teal)]),
                                          if (bid.note != null) ...[const SizedBox(height: 10), Text('“${bid.note}”', style: dj(14.5, height: 1.5))],
                                        ],
                                      ),
                                    ),
                                  ],
                                  _Skills(p: p),
                                  _Ratings(p: p),
                                  _Reviews(p: p),
                                  SectionLabel('Why you can trust them'),
                                  DjCard(
                                    child: Column(
                                      children: [
                                        _Trust(Symbols.badge_rounded, p['verified'] == true ? 'Identity verified' : 'Verification in progress', p['verified'] == true ? 'Ghana Card checked by D-JOBS' : 'D-JOBS is still checking', ok: p['verified'] == true),
                                        _Trust(Symbols.lock_rounded, 'Paid through D-JOBS', 'Your money is held until you confirm the job', ok: true),
                                        _Trust(Symbols.visibility_off_rounded, 'Private by design', 'Phone numbers stay hidden; chat in the app', ok: true),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            FooterBar(
              child: DjButton(
                bid == null ? 'Back' : 'Choose $first · estimate ₵${bid.estimate}',
                onPressed: bid == null
                    ? () => Navigator.pop(context)
                    : !store.canPay || p?['available'] == false
                    ? null
                    : () {
                        store.pick(widget.artisanKey);
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaymentScreen()));
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.p, required this.name, required this.onBack});
  final Json p;
  final String name;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final url = p['photo_url'] as String?;
    final initials = name.trim().split(RegExp(r'\s+')).take(2).map((s) => s.isEmpty ? '' : s[0].toUpperCase()).join();
    final since = DateTime.tryParse('${p['member_since']}');
    final rating = (p['rating'] as num?)?.toDouble();
    // The API sends {code, name}; older answers sent just the code.
    final services = [
      for (final s in (p['services'] as List? ?? const []))
        s is Map ? '${s['name'] ?? categoryById('${s['code']}').name}' : categoryById('$s').name,
    ];
    return SliverAppBar(
      expandedHeight: (h * .44).clamp(300, 420),
      pinned: true,
      stretch: true,
      backgroundColor: DJ.brandNavy,
      surfaceTintColor: Colors.transparent,
      leading: Padding(padding: const EdgeInsets.all(6), child: IconBtn(Symbols.arrow_back_rounded, bg: DJ.ink.withValues(alpha: .45), color: DJ.cream, onTap: onBack)),
      title: Text(name, style: dj(17, weight: 750, color: DJ.cream)),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            url == null
                ? _Initials(initials)
                : Image.network(url, fit: BoxFit.cover, alignment: const Alignment(0, -.35), errorBuilder: (_, _, _) => _Initials(initials)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x660A2430), Color(0x000A2430), Color(0x330E3242), Color(0xF20E3242)],
                  stops: [0, .25, .55, 1],
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (p['verified'] == true) VerifiedPill(label: 'D-JOBS Verified', dark: true),
                        if (p['available'] == false)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
                            child: Text('Not taking jobs right now', style: dj(12, weight: 700, color: DJ.cream)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(name, style: djDisplay(32, color: DJ.cream, weight: 850)),
                    const SizedBox(height: 4),
                    Text(
                      [if (services.isNotEmpty) services.join(', '), if (p['district'] != null) '${p['district'] is Map ? (p['district'] as Map)['name'] : p['district']}', if (since != null) 'member since ${DateFormat('MMM yyyy').format(since)}'].join(' · '),
                      style: dj(14, color: DJ.cream.withValues(alpha: .85)),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          for (final (i, s) in [
                            (rating == null ? 'New' : '★ ${rating.toStringAsFixed(1)}', '${_LiveArtisanProfileScreenState._n(p['ratings_count'])} ratings'),
                            ('${_LiveArtisanProfileScreenState._n(p['jobs_count'] ?? p['jobs_done'])}', 'jobs done'),
                            ('${_LiveArtisanProfileScreenState._n(p['years_experience'])} yrs', 'experience'),
                          ].indexed)
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                decoration: BoxDecoration(border: i > 0 ? Border(left: BorderSide(color: DJ.cream.withValues(alpha: .14))) : null),
                                child: Column(
                                  children: [
                                    Text(s.$1, style: dj(16.5, weight: 800, color: i == 0 ? DJ.gold : DJ.cream)),
                                    Text(s.$2, style: dj(11.5, color: DJ.cream.withValues(alpha: .7))),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(color: DJ.brandTeal, alignment: Alignment.center, child: Text(text, style: dj(72, weight: 800, color: DJ.cream)));
}

class _Skills extends StatelessWidget {
  const _Skills({required this.p});
  final Json p;
  @override
  Widget build(BuildContext context) {
    final skills = [
      for (final s in (p['skills'] as List? ?? const []))
        s is Map ? '${s['name'] ?? s['code']}' : '$s',
    ];
    if (skills.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('Skills'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in skills)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.hairline()),
                child: Text(s, style: dj(13, weight: 650)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Five bars, filling in from the left.
class _Ratings extends StatelessWidget {
  const _Ratings({required this.p});
  final Json p;
  @override
  Widget build(BuildContext context) {
    final b = p['rating_breakdown'];
    int count(int star) => switch (b) {
      Map m => ((m['$star'] ?? m[star]) as num?)?.toInt() ?? 0,
      List l when l.length >= 5 => (l[star - 1] as num?)?.toInt() ?? 0,
      _ => 0,
    };
    final total = [for (var s = 1; s <= 5; s++) count(s)].fold<int>(0, (a, b) => a + b);
    if (total == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('Ratings', trailing: Text('$total', style: dj(13, weight: 700, color: DJ.mute))),
        DjCard(
          child: Column(
            children: [
              for (var s = 5; s >= 1; s--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(width: 26, child: Text('$s★', style: dj(12.5, weight: 700, color: DJ.mute))),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: count(s) / total),
                            duration: Duration(milliseconds: calm(context) ? 0 : 500 + 90 * (5 - s)),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, color: DJ.gold, backgroundColor: DJ.sand),
                          ),
                        ),
                      ),
                      SizedBox(width: 34, child: Text('${count(s)}', textAlign: TextAlign.right, style: dj(12.5, color: DJ.mute))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Reviews extends StatelessWidget {
  const _Reviews({required this.p});
  final Json p;
  @override
  Widget build(BuildContext context) {
    final reviews = (p['reviews'] as List? ?? const []).whereType<Json>().take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('Latest reviews'),
        if (reviews.isEmpty)
          Text('No reviews yet. Be one of the first.', style: dj(14, color: DJ.mute))
        else
          for (final (i, r) in reviews.indexed)
            Reveal(
              index: i,
              child: DjCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Stars(value: (r['rating'] as num?) ?? 0, size: 15),
                        const Spacer(),
                        if (DateTime.tryParse('${r['created_at'] ?? r['at'] ?? r['date']}') case final d?) Text(DateFormat('d MMM yyyy').format(d), style: dj(12, color: DJ.faint)),
                      ],
                    ),
                    if ('${r['text'] ?? r['review'] ?? r['comment'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('${r['text'] ?? r['review'] ?? r['comment']}', style: dj(14, height: 1.45)),
                    ],
                    if ((r['tags'] as List? ?? const []).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6, children: [for (final t in r['tags'] as List) Pill('$t', tone: PillTone.neutral)]),
                    ],
                    if (r['name'] != null || r['customer'] != null) ...[
                      const SizedBox(height: 6),
                      Text('${r['name'] ?? r['customer']}', style: dj(12.5, weight: 700, color: DJ.mute)),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _Trust extends StatelessWidget {
  const _Trust(this.icon, this.title, this.text, {required this.ok});
  final IconData icon;
  final String title, text;
  final bool ok;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        IconTile(icon, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(title, style: dj(14.5, weight: 700)), Text(text, style: dj(12.5, color: DJ.mute))],
          ),
        ),
        Icon(ok ? Symbols.check_circle_rounded : Symbols.hourglass_top_rounded, fill: 1, size: 22, color: ok ? DJ.gold : DJ.faint),
      ],
    ),
  );
}
