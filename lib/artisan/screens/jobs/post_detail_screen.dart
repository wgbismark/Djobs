import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/job_media.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Urgency capsule colours (iOS system tints).
(Color, Color, IconData) urgencyStyle(String u) => switch (u) {
  'As soon as possible' ||
  'Today' => (DJ.orangeSoft, DJ.orange, Symbols.bolt_rounded),
  'This week' => (DJ.accentSoft, DJ.accent, Symbols.calendar_today_rounded),
  _ => (DJ.sand, DJ.mute, Symbols.schedule_rounded),
};

class Capsule extends StatelessWidget {
  const Capsule(
    this.label, {
    super.key,
    required this.bg,
    required this.fg,
    this.icon,
  });
  final String label;
  final Color bg, fg;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: fg, fill: 1),
          const SizedBox(width: 4),
        ],
        Text(label, style: dj(12.5, weight: 700, color: fg)),
      ],
    ),
  );
}

Widget customerAvatar(ArtJob j, double size) => j.customerPhoto.isNotEmpty
    ? PersonAvatar(
        id: j.id,
        photoUrl: j.customerPhoto,
        initials: j.customer[0],
        tone: DJ.gold,
        size: size,
      )
    : j.serverId != null
    // Customers stay anonymous until booked: a plain person mark, not made-up initials.
    ? Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: DJ.accentSoft),
        child: Icon(
          Symbols.person_rounded,
          fill: 1,
          size: size * .55,
          color: DJ.accent,
        ),
      )
    : Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [DJ.accent, DJ.accent.withValues(alpha: .7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Text(
          j.customer.split(' ').map((s) => s[0]).join(),
          style: dj(size * .36, weight: 750, color: Colors.white),
        ),
      );

/// Feed card for a customer's job post (App Store "Today" card feel).
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.job});
  final ArtJob job;

  void _open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => PostDetailScreen(job: job)));

  @override
  Widget build(BuildContext context) {
    final j = job;
    final sent = j.status == ArtStatus.bidSent;
    final (ubg, ufg, uic) = urgencyStyle(j.urgency);
    final cat = categoryById(j.category);
    final hasMedia =
        j.photos + j.videoSec + j.voiceSec > 0 || j.serverId == null;
    return DjCard(
      padding: EdgeInsets.zero,
      onTap: () => _open(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Photo/video first: what the job looks like, with when and how far on top.
          Hero(
            tag: 'post-media-${j.id}',
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(DJ.rCard),
              ),
              child: SizedBox(
                height: hasMedia ? 168 : 92,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    hasMedia
                        ? _Header(j, fallback: DJ.sand)
                        : ColoredBox(
                            color: DJ.accentSoft,
                            child: Align(
                              alignment: const Alignment(.85, 0),
                              child: Icon(
                                cat.icon,
                                size: 56,
                                color: DJ.accent.withValues(alpha: .35),
                              ),
                            ),
                          ),
                    if (hasMedia)
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x40000000),
                              Color(0x00000000),
                              Color(0x99000000),
                            ],
                            stops: [0, .45, 1],
                          ),
                        ),
                      ),
                    if (j.videoSec > 0)
                      Center(
                        child: _GlassCircle(
                          icon: Symbols.play_arrow_rounded,
                          size: 46,
                        ),
                      ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Capsule(
                        j.urgency == 'As soon as possible' ? 'ASAP' : j.urgency,
                        bg: ubg,
                        fg: ufg,
                        icon: uic,
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: _GlassTag(Symbols.near_me_rounded, j.kmLabel),
                    ),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Row(
                        children: [
                          if (j.videoSec > 0)
                            _GlassTag(
                              Symbols.videocam_rounded,
                              '0:${j.videoSec.toString().padLeft(2, '0')}',
                            ),
                          if (j.voiceSec > 0)
                            _GlassTag(
                              Symbols.mic_rounded,
                              '0:${j.voiceSec.toString().padLeft(2, '0')}',
                            ),
                          if (j.photos > 0)
                            _GlassTag(
                              Symbols.photo_library_rounded,
                              '${j.photos}',
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(cat.icon, size: 16, color: DJ.accent, fill: 1),
                    const SizedBox(width: 6),
                    Text(
                      cat.name.toUpperCase(),
                      style: dj(
                        11.5,
                        weight: 800,
                        color: DJ.accent,
                        spacing: .06,
                      ),
                    ),
                    const Spacer(),
                    Text(j.postedLabel, style: dj(11.5, color: DJ.faint)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  j.desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: dj(16, weight: 700, height: 1.3, spacing: -.01),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Symbols.location_on_rounded,
                      size: 15,
                      color: DJ.mute,
                      fill: 1,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        j.area.isNotEmpty ? j.area : j.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: dj(13, color: DJ.mute, weight: 600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: DJ.line),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: sent
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Your estimate',
                                  style: dj(11.5, color: DJ.mute),
                                ),
                                Text(
                                  '₵${j.estimate}',
                                  style: dj(20, weight: 800, tabular: true),
                                ),
                              ],
                            )
                          : j.suggested > 0
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  j.serverId != null
                                      ? 'Customer’s budget'
                                      : 'Suggested',
                                  style: dj(11.5, color: DJ.mute),
                                ),
                                Text(
                                  '₵${j.suggested}',
                                  style: dj(20, weight: 800, tabular: true),
                                ),
                              ],
                            )
                          : Text(
                              'Name your price',
                              style: dj(14, weight: 650, color: DJ.mute),
                            ),
                    ),
                    if (sent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: DJ.greenSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PulseDot(color: DJ.green, size: 6),
                            const SizedBox(width: 6),
                            Text(
                              'Sent · waiting',
                              style: dj(12.5, weight: 750, color: DJ.green),
                            ),
                          ],
                        ),
                      )
                    else
                      DjButton(
                        'Send estimate',
                        expand: false,
                        height: 42,
                        icon: Symbols.send_rounded,
                        onPressed: () => _open(context),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassTag extends StatelessWidget {
  const _GlassTag(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          color: Colors.white.withValues(alpha: .22),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white, fill: 1),
              const SizedBox(width: 4),
              Text(label, style: dj(12, weight: 700, color: Colors.white)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GlassCircle extends StatelessWidget {
  const _GlassCircle({required this.icon, this.size = 44, this.onTap});
  final IconData icon;
  final double size;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .25),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: .35)),
          ),
          child: Icon(icon, color: Colors.white, size: size * .5, fill: 1),
        ),
      ),
    ),
  );
}

/// Job post details: photo header, the problem, attachments, location, and the estimate form.
class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({super.key, required this.job});
  final ArtJob job;
  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  late final bool _wasSent = widget.job.status == ArtStatus.bidSent;
  late int _amount = _wasSent ? widget.job.estimate : widget.job.suggested;
  late final _amountCtl = TextEditingController(
    text: _amount > 0 ? '$_amount' : '',
  );
  // Real jobs start empty: the artisan writes their own note. Demo jobs keep a sample.
  late final _note = TextEditingController(
    text: widget.job.serverId != null ? (widget.job.note ?? '') : 'From your video it looks like a loose trap joint. If the pipe is cracked I may need to replace a section.',
  );
  bool _playing = false;
  bool _sending = false;
  RouteInfo? _route;

  Future<void> _send(ArtJob j) async {
    if (_amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Enter your price first.'),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    final store = context.read<WorkStore>();
    final err = await (_wasSent
        ? store.changeEstimate(j, _amount, _note.text)
        : store.sendEstimate(j, _amount, _note.text));
    if (!mounted) return;
    setState(() => _sending = false);
    if (err == null) {
      HapticFeedback.mediumImpact();
      Navigator.maybePop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: DJ.red,
          content: Text(err),
        ),
      );
    }
  }

  bool _collapsed = false;
  late final ScrollController _scroll = ScrollController()
    ..addListener(() {
      final c = _scroll.offset > 250;
      if (c != _collapsed) setState(() => _collapsed = c);
    });

  @override
  void initState() {
    super.initState();
    _note.addListener(() => mounted ? setState(() {}) : null);
    // The media links last 30 minutes: get fresh ones each time the job is opened.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<WorkStore>().refreshMedia(widget.job);
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _set(int v) {
    setState(() {
      _amount = max(0, v);
      _amountCtl.text = '$_amount';
    });
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final cat = categoryById(j.category);
    final (ubg, ufg, uic) = urgencyStyle(j.urgency);
    final top = MediaQuery.of(context).padding.top;
    final bottom = MediaQuery.of(context).padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: DJ.paper,
        body: Stack(
          children: [
            ListView(
              controller: _scroll,
              padding: EdgeInsets.only(bottom: 120 + bottom),
              children: [
                // ── Photo header ──
                SizedBox(
                  height: 320,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: 'post-media-${j.id}',
                        child: _Header(j, fallback: DJ.brandNavy),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x80000000),
                              Color(0x00000000),
                              Color(0x00000000),
                              Color(0xB3000000),
                            ],
                            stops: [0, .3, .55, 1],
                          ),
                        ),
                      ),
                      if (j.videoSec > 0)
                        Center(
                          child: _GlassCircle(
                            icon: Symbols.play_arrow_rounded,
                            size: 64,
                            onTap: () {
                              final v = j.media
                                  .where(
                                    (m) =>
                                        m['kind'] == 'video' &&
                                        m['url'] != null,
                                  )
                                  .firstOrNull;
                              if (v != null)
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        VideoPage(url: '${v['url']}'),
                                  ),
                                );
                            },
                          ),
                        ),
                      Positioned(
                        left: 22,
                        right: 22,
                        bottom: 46,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'NEW JOB REQUEST',
                              style: dj(
                                11.5,
                                weight: 800,
                                color: DJ.gold,
                                spacing: .12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              cat.name,
                              style: djDisplay(32, color: Colors.white),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${j.serverRef ?? j.id} · ${j.postedLabel}',
                              style: dj(
                                13,
                                color: Colors.white.withValues(alpha: .8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Content sheet ──
                Transform.translate(
                  offset: const Offset(0, -26),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                    decoration: BoxDecoration(
                      color: DJ.paper,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            customerAvatar(j, 52),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(j.customer, style: dj(18, weight: 750)),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Icon(
                                        Symbols.verified_user_rounded,
                                        size: 14,
                                        fill: 1,
                                        color: DJ.green,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          j.serverId != null
                                              ? 'Phone-verified D-JOBS customer'
                                              : 'Verified · 8 jobs on D-JOBS',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: dj(12.5, color: DJ.mute),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            // Chat opens once the customer books you.
                            if (j.serverId == null)
                              SoftIconButton(
                                Symbols.chat_bubble_rounded,
                                size: 44,
                                color: DJ.accent,
                                onTap: () {},
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Capsule(j.urgency, bg: ubg, fg: ufg, icon: uic),
                            Capsule(
                              '${j.kmLabel} away',
                              bg: DJ.accentSoft,
                              fg: DJ.accent,
                              icon: Symbols.near_me_rounded,
                            ),
                            Capsule(
                              'Escrow protected',
                              bg: DJ.greenSoft,
                              fg: DJ.green,
                              icon: Symbols.lock_rounded,
                            ),
                          ],
                        ),
                        _section('The problem'),
                        Text(j.desc, style: dj(17, weight: 500, height: 1.5)),
                        if (j.media.isNotEmpty ||
                            j.photos + j.videoSec + j.voiceSec > 0)
                          _section(
                            j.serverId != null
                                ? 'What the customer sent'
                                : 'What ${j.customerFirst} sent',
                          ),
                        if (j.media.isNotEmpty)
                          JobMediaStrip(media: j.media)
                        else if (j.serverId == null)
                          SizedBox(
                            height: 96,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              children: [
                                if (j.videoSec > 0)
                                  Container(
                                    width: 140,
                                    margin: const EdgeInsets.only(right: 12),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: DJ.liftSm(),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          SmartImage(
                                            'assets/images/categories/${j.category}.jpg',
                                            fallback: Container(color: DJ.sand),
                                          ),
                                          Container(color: Colors.black26),
                                          Center(
                                            child: _GlassCircle(
                                              icon: Symbols.play_arrow_rounded,
                                              size: 38,
                                            ),
                                          ),
                                          Positioned(
                                            right: 8,
                                            bottom: 6,
                                            child: Text(
                                              '0:${j.videoSec.toString().padLeft(2, '0')}',
                                              style: dj(
                                                12,
                                                weight: 700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (j.voiceSec > 0)
                                  Container(
                                    width: 200,
                                    margin: const EdgeInsets.only(right: 12),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: DJ.white,
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: DJ.liftSm(),
                                    ),
                                    child: Row(
                                      children: [
                                        SoftIconButton(
                                          _playing
                                              ? Symbols.pause_rounded
                                              : Symbols.play_arrow_rounded,
                                          size: 44,
                                          color: DJ.accent,
                                          onTap: () {
                                            setState(
                                              () => _playing = !_playing,
                                            );
                                            if (_playing)
                                              Future.delayed(
                                                const Duration(
                                                  milliseconds: 2500,
                                                ),
                                                () => mounted
                                                    ? setState(
                                                        () => _playing = false,
                                                      )
                                                    : null,
                                              );
                                          },
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  for (var i = 0; i < 20; i++)
                                                    AnimatedContainer(
                                                      duration: const Duration(
                                                        milliseconds: 250,
                                                      ),
                                                      width: 2.5,
                                                      height:
                                                          4 +
                                                          (sin(i * 1.7)).abs() *
                                                              18,
                                                      margin:
                                                          const EdgeInsets.only(
                                                            right: 2,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            _playing && i < 10
                                                            ? DJ.accent
                                                            : DJ.faint,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              2,
                                                            ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Voice note · 0:${j.voiceSec.toString().padLeft(2, '0')}',
                                                style: dj(
                                                  12,
                                                  weight: 600,
                                                  color: DJ.mute,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                for (var i = 0; i < j.photos; i++)
                                  Container(
                                    width: 96,
                                    margin: const EdgeInsets.only(right: 12),
                                    decoration: BoxDecoration(
                                      color: DJ.white,
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: DJ.liftSm(),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Symbols.image_rounded,
                                          color: DJ.accent,
                                          size: 26,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Photo ${i + 1}',
                                          style: dj(
                                            12,
                                            weight: 600,
                                            color: DJ.mute,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        _section('Location'),
                        DjCard(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              mapsOn
                                  ? _FromHere(
                                      job: j,
                                      onRoute: (r) =>
                                          setState(() => _route = r),
                                    )
                                  : MapBox(
                                      height: 120,
                                      children: [
                                        Align(
                                          alignment: const Alignment(0, -.2),
                                          child: PinIcon(size: 38),
                                        ),
                                      ],
                                    ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            j.address,
                                            style: dj(15, weight: 650),
                                          ),
                                          Text(
                                            _route != null && _route!.real
                                                ? '${(_route!.meters / 1000).toStringAsFixed(1)} km from you · about ${(_route!.seconds / 60).ceil()} min by car'
                                                : (j.km < .5
                                                      ? '${j.kmLabel} · a short walk away'
                                                      : '${j.kmLabel} · about ${(j.km * 5).round() + 4} min by car'),
                                            style: dj(12.5, color: DJ.mute),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (j.at != null)
                                      Tap(
                                        onTap: () => showDirections(
                                          context,
                                          j.at!,
                                          title: j.address,
                                        ),
                                        child: Icon(
                                          Symbols.directions_rounded,
                                          color: DJ.accent,
                                          fill: 1,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        _section('Your estimate'),
                        if (_wasSent)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: DJ.greenSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.check_circle_rounded,
                                  fill: 1,
                                  color: DJ.green,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'You sent ₵${j.estimate}. You can change or withdraw it until the customer books.',
                                    style: dj(
                                      13,
                                      weight: 600,
                                      color: DJ.green,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                          decoration: BoxDecoration(
                            color: DJ.white,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: DJ.lift(),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  SoftIconButton(
                                    Symbols.remove_rounded,
                                    onTap: () => _set(_amount - 10),
                                  ),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text(
                                          'LABOUR',
                                          style: dj(
                                            11,
                                            weight: 750,
                                            color: DJ.mute,
                                            spacing: .1,
                                          ),
                                        ),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Text(
                                              '₵',
                                              style: dj(
                                                26,
                                                weight: 700,
                                                color: DJ.mute,
                                              ),
                                            ),
                                            IntrinsicWidth(
                                              child: TextField(
                                                controller: _amountCtl,
                                                textAlign: TextAlign.center,
                                                keyboardType:
                                                    TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                    5,
                                                  ),
                                                ],
                                                onChanged: (v) => setState(
                                                  () => _amount =
                                                      int.tryParse(v) ?? 0,
                                                ),
                                                style: djDisplay(
                                                  44,
                                                  color: DJ.navy,
                                                  height: 1.1,
                                                ),
                                                cursorColor: DJ.accent,
                                                decoration:
                                                    const InputDecoration(
                                                      border: InputBorder.none,
                                                      isDense: true,
                                                      contentPadding:
                                                          EdgeInsets.zero,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  SoftIconButton(
                                    Symbols.add_rounded,
                                    onTap: () => _set(_amount + 10),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              if (j.suggested > 0) ...[
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final v in [
                                      j.suggested - 40,
                                      j.suggested,
                                      j.suggested + 40,
                                    ])
                                      if (v > 0)
                                        DjChip(
                                          v == j.suggested ? '₵$v ★' : '₵$v',
                                          active: _amount == v,
                                          onTap: () => _set(v),
                                        ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  j.serverId != null
                                      ? '★ the customer’s budget'
                                      : '★ suggested for this kind of job in ${j.area}',
                                  style: dj(12, color: DJ.mute),
                                ),
                              ] else
                                Text(
                                  'Type your price for the labour',
                                  style: dj(12.5, color: DJ.mute),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          decoration: DJ.well(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          child: TextField(
                            controller: _note,
                            maxLines: 4,
                            minLines: 2,
                            style: dj(15, height: 1.45),
                            cursorColor: DJ.accent,
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText:
                                  'Add a note for ${j.customerFirst} (optional)',
                              hintStyle: dj(15, color: DJ.faint),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        for (final (ic, t) in [
                          (
                            Symbols.handyman_rounded,
                            'Your estimate covers labour. Materials are estimated separately later.',
                          ),
                          (
                            Symbols.edit_note_rounded,
                            'You confirm the final fee after inspecting — ${j.customerFirst} approves any change.',
                          ),
                          (
                            Symbols.lock_rounded,
                            '${j.customerCap} pays into escrow. You’re paid when the job is confirmed.',
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(ic, size: 18, color: DJ.mute),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    t,
                                    style: dj(
                                      13.5,
                                      color: DJ.mute,
                                      height: 1.4,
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
            // Frosted title bar that fades in once the photo scrolls away (iOS large-title style).
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                ignoring: !_collapsed,
                child: AnimatedOpacity(
                  opacity: _collapsed ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        height: top + 56,
                        padding: EdgeInsets.only(top: top),
                        decoration: BoxDecoration(
                          color: DJ.paper.withValues(alpha: .85),
                          border: Border(bottom: BorderSide(color: DJ.line)),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: Icon(
                                Symbols.arrow_back_ios_new_rounded,
                                color: DJ.accent,
                                size: 20,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${cat.name} · ${j.customerFirst}',
                                textAlign: TextAlign.center,
                                style: dj(16.5, weight: 700),
                              ),
                            ),
                            if (j.serverId == null)
                              IconButton(
                                onPressed: () {},
                                icon: Icon(
                                  Symbols.ios_share_rounded,
                                  color: DJ.accent,
                                  size: 20,
                                ),
                              )
                            else
                              const SizedBox(width: 48),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Glass controls over the photo
            Positioned(
              left: 16,
              right: 16,
              top: top + 8,
              child: IgnorePointer(
                ignoring: _collapsed,
                child: AnimatedOpacity(
                  opacity: _collapsed ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: Row(
                    children: [
                      _GlassCircle(
                        icon: Symbols.arrow_back_rounded,
                        onTap: () => Navigator.pop(context),
                      ),
                      const Spacer(),
                      if (j.serverId == null)
                        _GlassCircle(
                          icon: Symbols.ios_share_rounded,
                          onTap: () {},
                        ),
                    ],
                  ),
                ),
              ),
            ),
            // Sticky glass action bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Container(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
                    decoration: BoxDecoration(
                      color: DJ.paper.withValues(alpha: .82),
                      border: Border(top: BorderSide(color: DJ.line)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: _wasSent ? 124 : 108,
                          child: DjButton(
                            _wasSent ? 'Withdraw' : 'Skip',
                            variant: BtnVariant.secondary,
                            onPressed: _sending
                                ? null
                                : () async {
                                    final store = context.read<WorkStore>();
                                    if (!_wasSent) {
                                      store.skip(j);
                                      Navigator.maybePop(context);
                                      return;
                                    }
                                    setState(() => _sending = true);
                                    final err = await store.withdrawEstimate(j);
                                    if (!context.mounted) return;
                                    setState(() => _sending = false);
                                    if (err == null) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          content: Text(
                                            'Estimate withdrawn. The job is back in your list.',
                                          ),
                                        ),
                                      );
                                      Navigator.maybePop(context);
                                    } else {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          backgroundColor: DJ.red,
                                          content: Text(err),
                                        ),
                                      );
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DjButton(
                            _sending
                                ? 'Sending…'
                                : (_wasSent
                                      ? (_amount == j.estimate &&
                                                _note.text.trim() ==
                                                    (j.note ?? '')
                                            ? 'Sent · ₵$_amount'
                                            : 'Update to ₵$_amount')
                                      : 'Send ₵$_amount'),
                            icon: _wasSent
                                ? Symbols.edit_rounded
                                : Symbols.send_rounded,
                            loading: _sending,
                            onPressed:
                                _amount > 0 &&
                                    !_sending &&
                                    !(_wasSent &&
                                        _amount == j.estimate &&
                                        _note.text.trim() == (j.note ?? ''))
                                ? () => _send(j)
                                : null,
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

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Text(t, style: dj(19, weight: 750)),
  );
}

/// The job's first photo when the customer sent one, otherwise the trade's picture.
class _Header extends StatelessWidget {
  const _Header(this.j, {required this.fallback});
  final ArtJob j;
  final Color fallback;
  @override
  Widget build(BuildContext context) {
    final p = firstPhotoUrl(j.media);
    final stock = SmartImage(
      'assets/images/categories/${j.category}.jpg',
      fallback: Container(color: fallback),
    );
    if (p == null) return stock;
    return Image.network(
      p,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => stock,
      loadingBuilder: (_, c, e) => e == null ? c : stock,
    );
  }
}

/// The route from where the artisan is now to the job, with their own pin.
/// Until the phone's location is known, it shows the job's spot.
class _FromHere extends StatefulWidget {
  const _FromHere({required this.job, required this.onRoute});
  final ArtJob job;
  final ValueChanged<RouteInfo> onRoute;
  @override
  State<_FromHere> createState() => _FromHereState();
}

class _FromHereState extends State<_FromHere> {
  LatLng? _me;

  @override
  void initState() {
    super.initState();
    artisanSpot().then((p) {
      if (mounted) setState(() => _me = p);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final to = widget.job.at;
    final me = _me;
    // No location from the server: no pin (another artisan was booked, or the request was cancelled).
    if (to == null) {
      return DjCard(
        child: Row(
          children: [
            Icon(Symbols.location_off_rounded, color: DJ.mute),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Location not available. This request was booked by someone else or cancelled.',
                style: dj(13, color: DJ.mute),
              ),
            ),
          ],
        ),
      );
    }
    if (me == null)
      return SpotMap(at: to, height: 170, title: widget.job.address);
    final who = context.read<SessionStore>().me;
    return RouteMap(
      from: me,
      to: to,
      progress: 0,
      personId: who?.id ?? 'me',
      initials: who?.initials ?? 'Me',
      tone: DJ.brandTeal,
      height: 190,
      onRoute: widget.onRoute,
      onTap: () => showDirections(context, to, title: widget.job.address),
    );
  }
}
