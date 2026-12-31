import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/chat/chat_screen.dart';
import 'package:djobs/core/support/support.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/core/notifications/notifications.dart';
import 'package:djobs/artisan/widgets/reference_status.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/artisan/screens/shell.dart';
import 'package:djobs/artisan/screens/jobs/job_sheets.dart';
import 'package:djobs/artisan/screens/jobs/post_detail_screen.dart';

class JobsScreen extends StatelessWidget {
  const JobsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final me = context.watch<SessionStore>().me!;
    final j = w.job;
    final h = DateTime.now().hour;
    final greet = h < 12
        ? 'Good morning'
        : (h < 17 ? 'Good afternoon' : 'Good evening');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: RefreshIndicator(
        color: DJ.teal,
        onRefresh: () async {
          await refreshArtisan(context);
          if (context.mounted) await loadReference(context);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 120),

          children: [
            _Header(greet: greet, w: w, me: me),
            const SizedBox(height: 22),
            const ReferenceStatus(),
            if (j != null) ...[
              const _Head('Current job'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, .05),
                        end: Offset.zero,
                      ).animate(a),
                      child: c,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey('${j.id}-${j.status}'),
                    child:
                        (j.status == ArtStatus.rated ||
                            j.status == ArtStatus.cancelled)
                        ? _Finished(job: j)
                        : ActiveJobCard(job: j),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!w.online)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: _Offline(onGoOnline: () => w.setOnline(true)),
              )
            else ...[
              if ((w.liveError ?? w.locationError) != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: _LiveProblem(
                    text: (w.liveError ?? w.locationError)!,
                    onRetry: w.retryLive,
                  ),
                ),
              _Head('Job posts near you', count: w.feed.length),
              if (w.feed.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _Waiting(
                    area: me.areas.isEmpty ? 'your area' : me.areas.join(', '),
                  ),
                )
              else
                for (final (i, p) in w.feed.indexed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Rise(
                      key: ValueKey(p.id),
                      index: i,
                      child: PostCard(job: p),
                    ),
                  ),
            ],
            if (w.done.isNotEmpty) ...[
              const _Head('Recent jobs'),
              for (final d in w.done.take(5))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: DjCard(
                    child: Row(
                      children: [
                        IconTile(categoryById(d.category).icon, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.customer, style: dj(14.5, weight: 700)),
                              Text(
                                '${d.id} · ${d.area}',
                                style: dj(12.5, color: DJ.mute),
                              ),
                            ],
                          ),
                        ),
                        if (d.serverId != null) ...[
                          SoftIconButton(
                            Symbols.chat_rounded,
                            size: 36,
                            color: DJ.accent,
                            onTap: () => djPush(
                              context,
                              ChatScreen(
                                jobId: d.serverId!,
                                me: 'artisan',
                                other: d.customerCap,
                                jobRef: d.serverRef,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Pill(
                          d.status == ArtStatus.cancelled ? 'Call-out' : 'Paid',
                          tone: d.status == ArtStatus.cancelled
                              ? PillTone.gold
                              : PillTone.teal,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.title, {this.count});
  final String title;
  final int? count;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
    child: Row(
      children: [
        Text(title, style: dj(19, weight: 800)),
        if (count != null && count! > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: DJ.gold,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$count', style: dj(12.5, weight: 800, color: DJ.ink)),
          ),
        ],
      ],
    ),
  );
}

/// Compact header: identity row, a real switch for availability, and today's numbers.
class _Header extends StatelessWidget {
  const _Header({required this.greet, required this.w, required this.me});
  final String greet;
  final WorkStore w;
  final ArtisanProfile me;

  static const _green = Color(0xFF34D399);

  IconData get _timeIcon {
    final h = DateTime.now().hour;
    if (h < 12) return Symbols.wb_sunny_rounded;
    if (h < 17) return Symbols.partly_cloudy_day_rounded;
    return Symbols.dark_mode_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final on = w.online;
    final today = DateFormat('EEE d MMM').format(DateTime.now());
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A2733), DJ.heroA, DJ.heroB],
          ),
        ),
        child: Stack(
          children: [
            // Soft brand glows behind everything.
            Positioned(
              top: -70,
              right: -50,
              child: _Glow(color: DJ.gold.withValues(alpha: .22), size: 220),
            ),
            Positioned(
              bottom: -90,
              left: -60,
              child: _Glow(
                color: DJ.brandTeal.withValues(alpha: .45),
                size: 260,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 12, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Tap(
                        onTap: () => ArtisanShell.goTab(context, 4),
                        child: Semantics(
                          button: true,
                          label: 'Open my profile',
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: on
                                  ? const LinearGradient(
                                      colors: [_green, Color(0xFF10B981)],
                                    )
                                  : LinearGradient(
                                      colors: [
                                        DJ.cream.withValues(alpha: .35),
                                        DJ.cream.withValues(alpha: .15),
                                      ],
                                    ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Color(0xFF0E3242),
                                shape: BoxShape.circle,
                              ),
                              child: PersonAvatar(
                                id: me.id,
                                photoUrl: me.photoUrl,
                                initials: me.initials,
                                tone: DJ.brandTeal,
                                size: 46,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _timeIcon,
                                  size: 15,
                                  color: DJ.gold,
                                  fill: 1,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    '$greet · $today',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: dj(
                                      12.5,
                                      weight: 650,
                                      color: DJ.cream.withValues(alpha: .72),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    me.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: djDisplay(
                                      20,
                                      weight: 800,
                                      color: DJ.cream,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Symbols.verified_rounded,
                                  size: 19,
                                  fill: 1,
                                  color: DJ.gold,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (signedInHere(context))
                        NotificationBell(
                          side: 'artisan',
                          builder: (_, n) => BellBadge(
                            count: n,
                            child: _GlassButton(
                              icon: Symbols.notifications_rounded,
                              label: 'Notifications',
                              onTap: () =>
                                  openNotifications(context, 'artisan'),
                            ),
                          ),
                        ),
                      if (!w.real) ...[
                        const SizedBox(width: 8),
                        _GlassButton(
                          icon: Symbols.science_rounded,
                          label: 'Demo controls',
                          onTap: () => showSimPanel(context),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Availability: big, clear, green when receiving jobs.
                  Tap(
                    scale: .985,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      w.setOnline(!w.online);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      decoration: BoxDecoration(
                        color: on
                            ? _green.withValues(alpha: .13)
                            : DJ.cream.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: on
                              ? _green.withValues(alpha: .45)
                              : DJ.cream.withValues(alpha: .12),
                        ),
                      ),
                      child: Row(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 320),
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: on
                                  ? _green.withValues(alpha: .2)
                                  : DJ.cream.withValues(alpha: .1),
                              shape: BoxShape.circle,
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: on
                                  ? Center(
                                      key: const ValueKey('on'),
                                      child: PulseDot(color: _green, size: 10),
                                    )
                                  : Icon(
                                      Symbols.power_settings_new_rounded,
                                      key: const ValueKey('off'),
                                      size: 22,
                                      color: DJ.cream.withValues(alpha: .7),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  on ? 'You’re online' : 'You’re offline',
                                  style: dj(16, weight: 800, color: DJ.cream),
                                ),
                                Text(
                                  on
                                      ? 'Receiving jobs near you'
                                      : 'Turn on to receive new jobs',
                                  style: dj(
                                    12.5,
                                    color: DJ.cream.withValues(alpha: .65),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _Switch(on: on),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _Stat(
                        icon: Symbols.payments_rounded,
                        tone: DJ.gold,
                        label: 'Today',
                        value: cedi(w.earnedToday),
                        onTap: () => ArtisanShell.goTab(context, 2),
                      ),
                      const SizedBox(width: 8),
                      _Stat(
                        icon: Symbols.star_rounded,
                        tone: const Color(0xFFFBBF24),
                        label: 'Rating',
                        value: w.real
                            ? (me.rating == null
                                  ? 'New'
                                  : me.rating!.toStringAsFixed(1))
                            : '4.9',
                        onTap: () => ArtisanShell.goTab(context, 4),
                      ),
                      const SizedBox(width: 8),
                      _Stat(
                        icon: Symbols.task_alt_rounded,
                        tone: const Color(0xFF5EEAD4),
                        label: 'Jobs',
                        value: w.real
                            ? '${me.jobsDone ?? 0}'
                            : '${212 + w.done.where((d) => d.status == ArtStatus.rated).length}',
                        onTap: () => ArtisanShell.goTab(context, 2),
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

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    ),
  );
}

/// A round glass button on the navy header.
class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Tap(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: DJ.cream.withValues(alpha: .09),
          shape: BoxShape.circle,
          border: Border.all(color: DJ.cream.withValues(alpha: .14)),
        ),
        child: Icon(icon, size: 21, color: DJ.cream),
      ),
    ),
  );
}

/// iOS-style switch (52×32) with a springy knob.
class _Switch extends StatelessWidget {
  const _Switch({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    width: 52,
    height: 32,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: on ? const Color(0xFF34C759) : DJ.cream.withValues(alpha: .22),
      borderRadius: BorderRadius.circular(16),
    ),
    child: AnimatedAlign(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One number on the header (today's money, rating, jobs done); tap to see more.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
    this.onTap,
  });
  final IconData icon;
  final Color tone;
  final String label, value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Tap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
        decoration: BoxDecoration(
          color: DJ.cream.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: DJ.cream.withValues(alpha: .08)),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: tone.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: tone, fill: 1),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: dj(15, weight: 800, color: DJ.cream),
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: dj(11, color: DJ.cream.withValues(alpha: .6)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A customer's job post in the feed. Tap to view media & send an estimate.
/// Full job post: media, details and the estimate form.
class _Offline extends StatelessWidget {
  const _Offline({required this.onGoOnline});
  final VoidCallback onGoOnline;
  @override
  Widget build(BuildContext context) => DjCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        IconTile(
          Symbols.bedtime_rounded,
          size: 64,
          radius: 22,
          bg: DJ.sand,
          fg: DJ.mute,
        ),
        const SizedBox(height: 14),
        Text('You’re offline', style: dj(18, weight: 800)),
        const SizedBox(height: 6),
        Text(
          'Go online to receive job requests from customers near you.',
          textAlign: TextAlign.center,
          style: dj(14, color: DJ.mute, height: 1.45),
        ),
        const SizedBox(height: 18),
        DjButton(
          'Go online',
          icon: Symbols.power_settings_new_rounded,
          onPressed: onGoOnline,
        ),
      ],
    ),
  );
}

/// Radar sweep while waiting for a request.
/// Why jobs may not be reaching the artisan, with a way to fix it.
class _LiveProblem extends StatefulWidget {
  const _LiveProblem({required this.text, required this.onRetry});
  final String text;
  final Future<void> Function() onRetry;
  @override
  State<_LiveProblem> createState() => _LiveProblemState();
}

class _LiveProblemState extends State<_LiveProblem> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => DjCard(
    color: DJ.goldSoft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Symbols.location_off_rounded, color: DJ.goldDeep, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'You may be missing jobs',
                    style: dj(14.5, weight: 800, color: DJ.goldInk),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.text,
                    style: dj(13, color: DJ.goldInk, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        DjButton(
          widget.text.startsWith('FACE_CHECK_IN_REVIEW')
              ? 'Check status'
              : 'Try again',
          height: 42,
          variant: BtnVariant.secondary,
          loading: _busy,
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    final required = widget.text.startsWith(
                      'FACE_CHECK_REQUIRED',
                    );
                    final inReview = widget.text.startsWith(
                      'FACE_CHECK_IN_REVIEW',
                    );
                    if (required || inReview) {
                      final canContinue = await openFaceCheck(
                        context,
                        FaceCheckPurpose.work,
                      );
                      if (!mounted || !canContinue) return;
                    }
                    await widget.onRetry();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
      ],
    ),
  );
}

class _Waiting extends StatefulWidget {
  const _Waiting({required this.area});
  final String area;
  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DjCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SizedBox(
            width: 170,
            height: 170,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(
                painter: _Radar(_c.value, DJ.teal, DJ.line),
                child: Center(child: DjMarkBadge()),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Looking for jobs near you', style: dj(18, weight: 800)),
          const SizedBox(height: 6),
          Text(
            'New requests near you show up here the moment a customer posts them.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class DjMarkBadge extends StatelessWidget {
  const DjMarkBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 54,
    height: 54,
    decoration: BoxDecoration(
      color: DJ.brandNavy,
      shape: BoxShape.circle,
      boxShadow: DJ.floating,
    ),
    child: Icon(Symbols.handyman_rounded, color: DJ.gold, fill: 1),
  );
}

class _Radar extends CustomPainter {
  _Radar(this.t, this.color, this.ring);
  final double t;
  final Color color, ring;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    for (final f in [1.0, .66, .33]) {
      canvas.drawCircle(
        c,
        r * f,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
        c,
        r * p,
        Paint()..color = color.withValues(alpha: (1 - p) * .18),
      );
    }
    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: pi / 2,
        colors: [color.withValues(alpha: 0), color.withValues(alpha: .35)],
        transform: GradientRotation(t * 2 * pi),
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, sweep);
    // a few "customer" dots
    for (final (a, d) in [(0.8, .55), (2.4, .8), (4.1, .4)]) {
      final o = c + Offset(cos(a) * r * d, sin(a) * r * d);
      canvas.drawCircle(o, 4, Paint()..color = DJ.gold);
    }
  }

  @override
  bool shouldRepaint(_Radar o) => o.t != t;
}

/// New job request card with media, distance and estimate input.
/// Video thumbnail, voice-note player, photos from the customer.
class MediaStrip extends StatefulWidget {
  const MediaStrip({super.key, required this.job, this.dark = true});
  final ArtJob job;
  final bool dark;
  @override
  State<MediaStrip> createState() => _MediaStripState();
}

class _MediaStripState extends State<MediaStrip> {
  bool _playing = false;
  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final fg = widget.dark ? DJ.cream : DJ.navy;
    final bg = widget.dark ? DJ.cream.withValues(alpha: .08) : DJ.sand;
    return SizedBox(
      height: 72,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (j.videoSec > 0)
            Container(
              width: 100,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SmartImage(
                    'assets/images/categories/${j.category}.jpg',
                    fallback: StripedBox(dark: true, radius: 0),
                  ),
                  Container(color: Colors.black.withValues(alpha: .35)),
                  Center(
                    child: Icon(
                      Symbols.play_circle_rounded,
                      fill: 1,
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 4,
                    child: Text(
                      '0:${j.videoSec.toString().padLeft(2, '0')}',
                      style: dj(11, weight: 700, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          if (j.voiceSec > 0)
            Container(
              width: 170,
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  IconBtn(
                    _playing
                        ? Symbols.pause_rounded
                        : Symbols.play_arrow_rounded,
                    size: 36,
                    bg: DJ.gold,
                    color: DJ.ink,
                    fill: true,
                    onTap: () {
                      setState(() => _playing = !_playing);
                      if (_playing)
                        Future.delayed(
                          const Duration(milliseconds: 2500),
                          () =>
                              mounted ? setState(() => _playing = false) : null,
                        );
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            for (var i = 0; i < 18; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: 2.5,
                                height: 4 + (sin(i * 1.7)).abs() * 14,
                                margin: const EdgeInsets.only(right: 2),
                                decoration: BoxDecoration(
                                  color: _playing && i < 9
                                      ? DJ.gold
                                      : fg.withValues(alpha: .4),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Voice · 0:${j.voiceSec.toString().padLeft(2, '0')}',
                          style: dj(
                            11,
                            weight: 650,
                            color: fg.withValues(alpha: .7),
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
              width: 72,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Symbols.image_rounded,
                color: fg.withValues(alpha: .5),
              ),
            ),
        ],
      ),
    );
  }
}

const _steps = [
  (ArtStatus.accepted, 'Booked'),
  (ArtStatus.onWay, 'On the way'),
  (ArtStatus.arrived, 'Arrived'),
  (ArtStatus.inProgress, 'Working'),
  (ArtStatus.completed, 'Done'),
];

int _stepIndex(ArtStatus s) => switch (s) {
  ArtStatus.accepted => 0,
  ArtStatus.onWay => 1,
  ArtStatus.arrived || ArtStatus.revision => 2,
  ArtStatus.inProgress => 3,
  _ => 4,
};

/// Active job: customer, progress, and the one action that matters now.
class ActiveJobCard extends StatelessWidget {
  const ActiveJobCard({super.key, required this.job});
  final ArtJob job;

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final j = job;
    final idx = _stepIndex(j.status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DjCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(
                  color: DJ.tealSoft,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(DJ.rCard),
                  ),
                ),
                child: Row(
                  children: [
                    PulseDot(color: DJ.teal, size: 7),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _title(j),
                        style: dj(15.5, weight: 800, color: DJ.teal),
                      ),
                    ),
                    Text(j.id, style: djMono(11.5, color: DJ.teal)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (j.customerPhoto.isNotEmpty)
                          PersonAvatar(
                            id: j.id,
                            photoUrl: j.customerPhoto,
                            initials: j.customer[0],
                            tone: DJ.gold,
                            size: 48,
                          )
                        else
                          IconTile(
                            Symbols.person_rounded,
                            size: 48,
                            radius: 24,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(j.customer, style: dj(16, weight: 800)),
                              Text(
                                j.address,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: dj(12.5, color: DJ.mute),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconBtn(
                          Symbols.chat_rounded,
                          bg: DJ.tealSoft,
                          color: DJ.teal,
                          iconSize: 20,
                          size: 40,
                          onTap: j.serverId == null
                              ? () {}
                              : () => djPush(
                                  context,
                                  ChatScreen(
                                    jobId: j.serverId!,
                                    me: 'artisan',
                                    other: j.customerCap,
                                    jobRef: j.serverRef,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 6),
                        IconBtn(
                          Symbols.call_rounded,
                          bg: DJ.navy,
                          color: DJ.paper,
                          iconSize: 20,
                          size: 40,
                          fill: true,
                          onTap: () {},
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < _steps.length; i++)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 400),
                                  height: 5,
                                  margin: const EdgeInsets.only(right: 4),
                                  decoration: BoxDecoration(
                                    color: i <= idx ? DJ.teal : DJ.sand,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _steps[i].$2,
                                  style: dj(
                                    10.5,
                                    weight: i == idx ? 800 : 550,
                                    color: i <= idx ? DJ.navy : DJ.faint,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _Fact('Agreed fee', cedi(j.finalFee)),
                        _Fact(
                          'In escrow',
                          cedi(j.estimate + serviceFeeOn(j.estimate)),
                        ),
                        if (j.ride != null)
                          _Fact(
                            'Ride',
                            '${j.ride!.name} · ${cedi(j.ride!.fare)}',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ..._action(context, w, j),
        if (j.undo != null && j.serverId != null) _UndoBar(job: j),
        if (j.serverId != null &&
            (j.status == ArtStatus.accepted || j.status == ArtStatus.onWay) &&
            j.canCancel)
          Center(
            child: Tap(
              onTap: () => showDjSheet<void>(
                context,
                scroll: true,
                builder: (_) => const _ArtisanCancelSheet(),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Can’t make it?',
                  style: dj(14, weight: 750, color: DJ.red),
                ),
              ),
            ),
          )
        else if (j.serverId != null &&
            const [
              ArtStatus.arrived,
              ArtStatus.revision,
              ArtStatus.inProgress,
            ].contains(j.status))
          Center(
            child: Tap(
              onTap: callSupport,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Need to stop this job? Call D-JOBS support',
                  style: dj(13.5, weight: 700, color: DJ.mute),
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        if (j.media.isNotEmpty)
          StagedJobMedia(
            media: j.media,
            who: {
              MediaStage.before: 'from ${j.customerFirst}',
              MediaStage.workDone: 'by you',
              MediaStage.after: 'from ${j.customerFirst}',
            },
            height: 72,
          )
        else if (j.serverId == null)
          MediaStrip(job: j, dark: false),
        const SizedBox(height: 8),
        ReportButton(
          side: CaseSide.artisan,
          jobId: j.id,
          serverJobId: j.serverId,
        ),
      ],
    );
  }

  String _title(ArtJob j) => switch (j.status) {
    ArtStatus.accepted => 'You got the job · head to ${j.customerFirst}',
    ArtStatus.onWay => 'On the way to ${j.customerFirst}',
    ArtStatus.arrived => 'Arrived · inspect the job',
    ArtStatus.revision =>
      'Waiting for ${j.customerFirst} to approve the new fee',
    ArtStatus.inProgress => 'Work in progress',
    ArtStatus.completed => 'Waiting for ${j.customerFirst} to confirm',
    _ => '',
  };

  List<Widget> _action(BuildContext context, WorkStore w, ArtJob j) {
    switch (j.status) {
      case ArtStatus.accepted:
        return [
          DjButton(
            w.busy ? 'Updating…' : 'Start travelling (own transport)',
            loading: w.busy,
            icon: Symbols.directions_walk_rounded,
            onPressed: w.busy ? null : () => _go(context, () => w.setOff()),
          ),
          const SizedBox(height: 10),
          DjButton(
            'Book a partner ride',
            variant: BtnVariant.secondary,
            icon: Symbols.local_taxi_rounded,
            onPressed: w.busy ? null : () => showRideSheet(context),
          ),
        ];
      case ArtStatus.onWay:
        return [
          _Info(
            Symbols.near_me_rounded,
            'Live location is shared with ${j.customerFirst} while you travel.',
          ),
          const SizedBox(height: 10),
          DjButton(
            w.busy ? 'Checking your location…' : 'I’ve arrived',
            loading: w.busy,
            variant: BtnVariant.gold,
            icon: Symbols.where_to_vote_rounded,
            onPressed: w.busy ? null : () => _go(context, w.arrived),
          ),
        ];
      case ArtStatus.arrived:
        return [
          _Info(
            Symbols.search_rounded,
            'Inspect the job. Confirm your estimate, or update the fee with a reason — ${j.customerFirst} must approve any change.',
          ),
          const SizedBox(height: 10),
          DjButton(
            w.busy ? 'Updating…' : 'Confirm ₵${j.finalFee} & start work',
            loading: w.busy,
            icon: Symbols.play_arrow_rounded,
            onPressed: w.busy ? null : () => _go(context, w.confirmFeeAndStart),
          ),
          const SizedBox(height: 10),
          DjButton(
            'Update the fee',
            variant: BtnVariant.secondary,
            icon: Symbols.edit_rounded,
            onPressed: w.busy ? null : () => showFeeSheet(context, j),
          ),
        ];
      case ArtStatus.revision:
        return [
          DjCard(
            border: DJ.gold,
            borderWidth: 2,
            child: Row(
              children: [
                Spinner(size: 20, color: DJ.goldDeep),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'New fee ₵${j.revision!.fee} sent',
                        style: dj(15, weight: 800),
                      ),
                      Text(
                        '“${j.revision!.reason}”',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: dj(12.5, color: DJ.mute),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ];
      case ArtStatus.inProgress:
        return [
          MaterialsPanel(job: j),
          const SizedBox(height: 10),
          if (j.materials == null) ...[
            DjButton(
              'Buy materials & send estimate',
              variant: BtnVariant.secondary,
              icon: Symbols.shopping_cart_rounded,
              onPressed: () => ArtisanShell.goTab(context, 1),
            ),
            const SizedBox(height: 10),
          ],
          DjButton(
            w.busy ? 'Updating…' : 'Complete job',
            loading: w.busy,
            variant: BtnVariant.gold,
            icon: Symbols.task_alt_rounded,
            onPressed:
                w.busy ||
                    w.completeBlocked ||
                    context.watch<CaseStore>().held(CaseSide.artisan, j.id)
                ? null
                : () => _finish(context, w, j),
          ),
          if (w.completeBlocked)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'You can complete the job once materials are confirmed.',
                textAlign: TextAlign.center,
                style: dj(12.5, color: DJ.mute),
              ),
            ),
        ];
      case ArtStatus.completed:
        final shown = mediaOf(j.media, MediaStage.workDone).length;
        return [
          _Info(
            Symbols.hourglass_top_rounded,
            'Escrow is released to your wallet as soon as ${j.customerFirst} confirms and rates.${shown == 0 ? '' : ' ${j.customerCap} can see your $shown picture${shown == 1 ? '' : 's'} of the work.'}',
          ),
        ];
      default:
        return [];
    }
  }
}

/// "Undo · 9:41 left" while the server still allows taking back the last step.
class _UndoBar extends StatefulWidget {
  const _UndoBar({required this.job});
  final ArtJob job;
  @override
  State<_UndoBar> createState() => _UndoBarState();
}

class _UndoBarState extends State<_UndoBar> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String get _what => switch ('${widget.job.undo?['stage']}') {
    'on_way' => '“On the way”',
    'arrived' => '“I’ve arrived”',
    'in_progress' => '“Start work”',
    'completed' => '“Complete job”',
    'revision' => 'the fee update',
    _ => 'your last step',
  };

  Future<void> _undo() async {
    setState(() => _busy = true);
    final err = await context.read<WorkStore>().undoStage();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ?? 'Undone. ${widget.job.customerCap} sees the change.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final until = widget.job.undoUntil;
    final left = until?.difference(DateTime.now());
    if (left == null || left.isNegative) return const SizedBox.shrink();
    final mm = left.inMinutes,
        ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DjButton(
        _busy ? 'Undoing…' : 'Undo $_what · $mm:$ss left',
        variant: BtnVariant.secondary,
        icon: Symbols.undo_rounded,
        onPressed: _busy ? null : _undo,
      ),
    );
  }
}

/// "Complete job": optional photos and a video of the work done, then "Mark complete".
/// Backing out keeps the picked pictures for next time; nothing is sent.
Future<void> _finish(BuildContext context, WorkStore w, ArtJob j) async {
  HapticFeedback.selectionClick();
  final api = w.api;
  final real = j.serverId != null && api != null;
  final done = await djPush<bool>(
    context,
    WorkMediaScreen(
      draftKey: 'work_done:${j.serverId ?? j.id}',
      title: 'Finish the job',
      lead:
          'Add photos of the work done, if you like. ${j.customerCap} sees them before confirming. You can also mark it complete without pictures.',
      sent: mediaOf(j.media, MediaStage.workDone),
      sentTitle: 'Already sent with this job',
      optional: true,
      action: (n) => n == 0
          ? 'Mark complete'
          : 'Mark complete with $n picture${n == 1 ? '' : 's'}',
      skipLabel: 'Mark complete without pictures',
      privacy: 'Only ${j.customerFirst}, you and D-JOBS staff can see these.',
      icon: Symbols.task_alt_rounded,
      send: real ? apiSender(api) : null,
      submit: (ids) => w.complete(media: ids),
    ),
  );
  if (done == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Marked complete. ${j.customerCap} will check the work and confirm.',
        ),
      ),
    );
  }
}

/// Run a stage change; if the server says no, show why (the card already shows the real status).

Future<void> _go(BuildContext context, Future<String?> Function() step) async {
  HapticFeedback.selectionClick();
  final err = await step();
  if (err != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: DJ.red,
        content: Text(err),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: dj(11.5, color: DJ.mute)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: dj(15, weight: 800),
        ),
      ],
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: DJ.tealSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: DJ.teal),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: dj(13.5, color: DJ.teal, height: 1.4)),
        ),
      ],
    ),
  );
}

/// Job finished (paid) or cancelled with call-out compensation.
class _Finished extends StatelessWidget {
  const _Finished({required this.job});
  final ArtJob job;
  @override
  Widget build(BuildContext context) {
    final p = payoutFor(job);
    final cancelled = job.status == ArtStatus.cancelled;
    return DjCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PopIn(
            child: IconTile(
              cancelled
                  ? Symbols.event_busy_rounded
                  : Symbols.celebration_rounded,
              size: 64,
              radius: 22,
              bg: cancelled ? DJ.goldSoft : DJ.tealSoft,
              fg: cancelled ? DJ.goldDeep : DJ.teal,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            cancelled ? 'Customer cancelled' : 'Job done · ${cedi(p.net)} paid',
            textAlign: TextAlign.center,
            style: dj(20, weight: 850),
          ),
          const SizedBox(height: 4),
          Text(
            cancelled
                ? 'You still get a call-out fee for coming out.'
                : '${job.customerCap} rated you ★★★★★',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          if (!cancelled) const ReferenceJobsLeft(),

          const SizedBox(height: 16),
          if (cancelled) ...[
            MoneyRow(
              'Transport${job.ride != null ? ' · ${job.ride!.name}' : ''}',
              ghs(job.callout!.transport),
            ),
            if (job.callout!.inconvenience > 0)
              MoneyRow('Inconvenience', ghs(job.callout!.inconvenience)),
          ] else ...[
            MoneyRow('Labour (final fee)', ghs(p.labour)),
            MoneyRow(
              'D-JOBS commission (10%)',
              '– ${ghs(p.commission)}',
              muted: true,
            ),
          ],
          if (p.materials > 0)
            MoneyRow('Materials recovered', '+ ${ghs(p.materials)}'),
          DashedDivider(),
          MoneyRow('Paid to your wallet', ghs(p.net), strong: true),
          const SizedBox(height: 16),
          DjButton(
            'Back to requests',
            onPressed: () => context.read<WorkStore>().closeJob(),
          ),
        ],
      ),
    );
  }
}

/// Materials state on the active job (MP rules), with the next action.
class MaterialsPanel extends StatelessWidget {
  const MaterialsPanel({super.key, required this.job});
  final ArtJob job;
  @override
  Widget build(BuildContext context) {
    final m = job.materials;
    if (m == null) return const SizedBox.shrink();
    final (
      String title,
      String sub,
      String? cta,
      VoidCallback? onTap,
    ) = switch (m.status) {
      MatStatus.estimate => (
        'Materials estimate sent',
        '${m.estId} · ${ghs(m.total)} · waiting for ${job.customerFirst}',
        null,
        null,
      ),
      MatStatus.approved => (
        'Estimate approved · go buy',
        'Buy at the named shop and capture the invoice.',
        'Capture purchase',
        () => showPurchaseSheet(context),
      ),
      MatStatus.variance => (
        'Price check · waiting',
        'Till price ${ghs(m.revised ?? 0)} is above the approved ${ghs(m.total)}.',
        null,
        null,
      ),
      MatStatus.purchased => (
        'Bought · ${ghs(m.total)}',
        'Invoice ${job.invoiceNo} captured. Record the delivery.',
        'Record delivery',
        () => showDeliverySheet(context),
      ),
      MatStatus.delivered => (
        'Delivered to site',
        'Check the items and confirm.',
        'Confirm materials',
        () => showAttestSheet(context),
      ),
      MatStatus.confirmed => (
        'Waiting for payment',
        '${job.customerCap} pays materials + 2.5% fee.',
        null,
        null,
      ),
      MatStatus.paid => (
        'Materials paid · ${ghs(m.total)}',
        'Recovered in your payout.',
        null,
        null,
      ),
      MatStatus.held => (
        'Order held · ${m.caseId}',
        'Shop code didn’t validate. Support will contact you.',
        null,
        null,
      ),
    };
    final waiting =
        cta == null && m.status != MatStatus.paid && m.status != MatStatus.held;
    final red = m.status == MatStatus.held || m.status == MatStatus.variance;
    return DjCard(
      border: red ? DJ.red : (cta != null ? DJ.gold : null),
      borderWidth: cta != null || red ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(
                red ? Symbols.gpp_maybe_rounded : Symbols.inventory_2_rounded,
                size: 42,
                bg: red ? DJ.redSoft : DJ.goldSoft,
                fg: red ? DJ.red : DJ.goldDeep,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: dj(15, weight: 800)),
                    Text(sub, style: dj(12.5, color: DJ.mute, height: 1.35)),
                  ],
                ),
              ),
              if (waiting) Spinner(size: 18, color: DJ.goldDeep),
            ],
          ),
          if (cta != null) ...[
            const SizedBox(height: 12),
            DjButton(cta, height: 46, onPressed: onTap),
          ],
        ],
      ),
    );
  }
}

/// "Can't make it?": every cancel counts, the third in 30 days pauses the account.
class _ArtisanCancelSheet extends StatefulWidget {
  const _ArtisanCancelSheet();
  @override
  State<_ArtisanCancelSheet> createState() => _ArtisanCancelSheetState();
}

class _ArtisanCancelSheetState extends State<_ArtisanCancelSheet> {
  final _t = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _count;

  static const _reasons = [
    'I’m sick',
    'Family emergency',
    'Transport problem',
    'I don’t have the right tools',
  ];

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<WorkStore>().cancelAsArtisan(
      _t.text.trim(),
      onCount: (c) => _count = c,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _error == null && !_busy && _count != null;
    if (done) {
      final c = _count!;
      final paused = c['paused'] == true;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: IconTile(
              paused
                  ? Symbols.pause_circle_rounded
                  : Symbols.event_busy_rounded,
              size: 64,
              radius: 32,
              iconSize: 30,
              fg: paused ? DJ.red : DJ.goldDeep,
              bg: paused ? DJ.redSoft : DJ.goldSoft,
              fill: true,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            paused ? 'Your account is paused' : 'Job cancelled',
            textAlign: TextAlign.center,
            style: djDisplay(24),
          ),
          const SizedBox(height: 8),
          Text(
            paused
                ? 'This is your ${c['count']}th cancel in ${c['in_last_days']} days. D-JOBS will review your account before you get new jobs. Call support on $supportNumber if you need to talk.'
                : 'The customer gets all their money back and the job goes to other artisans. You have cancelled ${c['count']} of ${c['limit']} times in the last ${c['in_last_days']} days.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute, height: 1.5),
          ),
          const SizedBox(height: 18),
          DjButton('Done', onPressed: () => Navigator.pop(context)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Can’t make it?', style: djDisplay(24)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: DJ.goldSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            'Every cancel counts. Your 3rd cancel within 30 days pauses your account until D-JOBS reviews it. The customer gets all their money back and the job goes to other artisans.',
            style: dj(13.5, color: DJ.goldInk, height: 1.45),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _reasons)
              DjChip(
                r,
                active: _t.text == r,
                onTap: () => setState(() => _t.text = r),
              ),
          ],
        ),
        const SizedBox(height: 10),
        DjInput(
          controller: _t,
          hint: 'Tell the customer why (3 to 300 characters)',
          maxLines: 3,
          minLines: 2,
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: dj(13.5, color: DJ.red, height: 1.4)),
          if (_error!.contains('support')) ...[
            const SizedBox(height: 8),
            DjButton(
              'Call support · $supportNumber',
              icon: Symbols.call_rounded,
              variant: BtnVariant.secondary,
              onPressed: callSupport,
            ),
          ],
        ],
        const SizedBox(height: 14),
        DjButton(
          'Cancel this job',
          variant: BtnVariant.danger,
          loading: _busy,
          onPressed:
              _busy || _t.text.trim().length < 3 || _t.text.trim().length > 300
              ? null
              : _go,
        ),
        const SizedBox(height: 6),
        DjButton(
          'Keep the job',
          variant: BtnVariant.ghost,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
