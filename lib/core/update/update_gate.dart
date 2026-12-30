import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:firebase_messaging/firebase_messaging.dart' show RemoteMessage;

import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/update/push.dart';
import 'package:djobs/core/update/update_service.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Around the whole app (chooser, customer, artisan and shop): after the splash and
/// whenever the app comes back to the front, shows "Update available", "Please
/// update" (forced) or, right after updating, "What's new". Never two at once.
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    super.key,
    required this.child,
    this.service,
    this.firstDelay = const Duration(milliseconds: 1800),
  });
  final Widget child;
  final UpdateService? service;
  final Duration firstDelay;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  late final UpdateService _service = widget.service ?? UpdateService();
  UpdatePlan? _plan;
  bool _checking = false;
  DateTime? _lastCheck;
  Timer? _first;

  AccountStore? _account;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _first = Timer(widget.firstDelay, _check);
    // Notifications are asked for only once someone has signed in.
    try {
      _account = context.read<AccountStore>()..addListener(_signedIn);
      WidgetsBinding.instance.addPostFrameCallback((_) => _signedIn());
    } catch (_) {}
    // Job and payment pushes: a banner while the app is open; tapped, the screen refreshes.
    UpdatePush.onForeground = _showBanner;
    UpdatePush.onOpen = _refreshFor;
  }

  bool _wasIn = false;

  void _signedIn() {
    final inNow = _account?.user != null;
    if (inNow == _wasIn) return;
    _wasIn = inNow;
    DjobsApi? api;
    try {
      api = context.read<DjobsApi>();
    } catch (_) {}
    if (inNow) {
      UpdatePush.askAfterSignIn().then((_) {
        if (api != null) UpdatePush.register(api);
      });
    } else if (api != null) {
      UpdatePush.signedOut(api);
    }
  }

  PushNote? _banner;
  Timer? _bannerTimer;

  void _showBanner(RemoteMessage m) {
    final title = m.notification?.title ?? '${m.data['title'] ?? ''}';
    final body = m.notification?.body ?? '${m.data['body'] ?? ''}';
    if (!mounted || (title.trim().isEmpty && body.trim().isEmpty)) return;
    HapticFeedback.lightImpact();
    _bannerTimer?.cancel();
    setState(() => _banner = PushNote(title.trim(), body.trim(), m.data));
    _bannerTimer = Timer(const Duration(seconds: 5), _hideBanner);
    _refreshFor(m.data); // the screen shows the change at once
  }

  void _hideBanner() {
    _bannerTimer?.cancel();
    if (mounted && _banner != null) setState(() => _banner = null);
  }

  /// Same as a live event: the job, payment or case screens look again now.
  void _refreshFor(Map<String, dynamic> data) {
    try {
      context.read<Realtime>().inject(
        LiveEvent('${data['type'] ?? 'push'}', Map<String, dynamic>.from(data)),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _first?.cancel();
    _bannerTimer?.cancel();
    UpdatePush.onForeground = null;
    UpdatePush.onOpen = null;
    _account?.removeListener(_signedIn);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Back from the store (or anywhere): look again, but not more than every 10 minutes
    // unless an update is being forced.
    final recent =
        _lastCheck != null &&
        DateTime.now().difference(_lastCheck!) < const Duration(minutes: 10);
    if (_plan?.kind == PlanKind.forced || !recent) _check();
  }

  bool _usedBefore() {
    try {
      return context.read<RoleStore>().role != null ||
          context.read<AccountStore>().user != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _check() async {
    if (_checking || !mounted) return;
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final plan = await _service.check(usedBefore: _usedBefore());
      if (!mounted) return;
      // A forced prompt stays; otherwise don't replace one on screen.
      if (plan == null && _plan?.kind == PlanKind.forced) {
        setState(() => _plan = null);
      } else if (plan != null &&
          (_plan == null || plan.kind == PlanKind.forced)) {
        setState(() => _plan = plan);
      }
    } catch (_) {
      // Never block the app over this.
    } finally {
      _checking = false;
    }
  }

  void _close() => setState(() => _plan = null);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: calm(context) ? 0 : 420),
            reverseDuration: Duration(milliseconds: calm(context) ? 0 : 260),
            switchInCurve: Curves.easeOutCubic,
            child: _plan == null
                ? const SizedBox.shrink(key: ValueKey('none'))
                : UpdateLayer(
                    key: ValueKey(_plan!.kind),
                    plan: _plan!,
                    onLater: () async {
                      await _service.later(_plan!);
                      _close();
                    },
                    onDone: () async {
                      await _service.seen(_plan!);
                      _close();
                    },
                  ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: calm(context) ? 0 : 420),
            reverseDuration: Duration(milliseconds: calm(context) ? 0 : 240),
            transitionBuilder: (c, a) => SlideTransition(
              position: Tween(begin: const Offset(0, -1.2), end: Offset.zero)
                  .animate(
                    CurvedAnimation(
                      parent: a,
                      curve: Curves.easeOutBack,
                      reverseCurve: Curves.easeInCubic,
                    ),
                  ),
              child: FadeTransition(opacity: a, child: c),
            ),
            child: _banner == null || _plan != null
                ? const SizedBox.shrink(key: ValueKey('no-banner'))
                : PushBanner(
                    key: ValueKey(_banner),
                    note: _banner!,
                    onTap: () {
                      _refreshFor(_banner!.data);
                      _hideBanner();
                    },
                    onDismiss: _hideBanner,
                  ),
          ),
        ),
      ],
    ),
  );
}

/// A push shown inside the app.
class PushNote {
  const PushNote(this.title, this.body, this.data);
  final String title, body;
  final Map<String, dynamic> data;
}

/// Like a phone notification, inside the app: slides down, swipe up or wait 5 s.
class PushBanner extends StatelessWidget {
  const PushBanner({
    super.key,
    required this.note,
    required this.onTap,
    required this.onDismiss,
  });
  final PushNote note;
  final VoidCallback onTap, onDismiss;

  IconData get _icon => switch ('${note.data['type'] ?? ''}') {
    'payment' || 'payout' => Symbols.payments_rounded,
    'job' || 'estimate' || 'booking' => Symbols.work_rounded,
    'chat' || 'message' => Symbols.chat_rounded,
    'case' => Symbols.support_agent_rounded,
    _ => Symbols.notifications_rounded,
  };

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Dismissible(
            key: ValueKey(note),
            direction: DismissDirection.up,
            onDismissed: (_) => onDismiss(),
            child: Material(
              type: MaterialType.transparency,
              child: GestureDetector(
                onTap: onTap,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
                      decoration: BoxDecoration(
                        color:
                            (DJ.isDark ? const Color(0xFF1C2A33) : Colors.white)
                                .withValues(alpha: .92),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: DJ.line.withValues(alpha: .6),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 30,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: DJ.heroGradient,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _icon,
                              color: DJ.gold,
                              size: 22,
                              fill: 1,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        note.title.isEmpty
                                            ? 'D-JOBS'
                                            : note.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: dj(
                                          14.5,
                                          weight: 800,
                                          color: DJ.navy,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'now',
                                      style: dj(11.5, color: DJ.mute),
                                    ),
                                  ],
                                ),
                                if (note.body.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    note.body,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: dj(
                                      13.5,
                                      color: DJ.mute,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ],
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
        ),
      ),
    ),
  );
}

IconData featureIcon(String name) => switch (name) {
  'bell' => Symbols.notifications_active_rounded,
  'handshake' => Symbols.handshake_rounded,
  'support' => Symbols.support_agent_rounded,
  'photo' => Symbols.photo_library_rounded,
  'camera' => Symbols.photo_camera_rounded,
  'shield' => Symbols.verified_user_rounded,
  'money' => Symbols.payments_rounded,
  'map' => Symbols.map_rounded,
  'chat' => Symbols.forum_rounded,
  'bolt' => Symbols.bolt_rounded,
  'work' => Symbols.work_rounded,
  _ => Symbols.auto_awesome_rounded,
};

Color _tone(int i) => [
  DJ.gold,
  DJ.brandTeal,
  const Color(0xFF34A853),
  const Color(0xFFE8710A),
  const Color(0xFF7B61FF),
][i % 5];

/// The prompt itself, above everything: blurred backdrop, then a card (update) or a
/// tall sheet (what's new).
class UpdateLayer extends StatefulWidget {
  const UpdateLayer({
    super.key,
    required this.plan,
    required this.onLater,
    required this.onDone,
  });
  final UpdatePlan plan;
  final VoidCallback onLater, onDone;

  @override
  State<UpdateLayer> createState() => _UpdateLayerState();
}

class _UpdateLayerState extends State<UpdateLayer> {
  bool _opening = false;
  String? _storeError;

  Future<void> _update() async {
    if (_opening) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _opening = true;
      _storeError = null;
    });
    final ok = await UpdateService.openStore(widget.plan.config.storeUrl);
    if (!mounted) return;
    setState(() {
      _opening = false;
      if (!ok) _storeError = 'Couldn’t open the store. Open Google Play or the App Store and search for D-JOBS.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final whatsNew = p.kind == PlanKind.whatsNew;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              // Tapping outside: only a soft prompt or "What's new" may be dismissed.
              onTap: p.kind == PlanKind.forced
                  ? null
                  : (whatsNew ? widget.onDone : widget.onLater),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: ColoredBox(
                  color: const Color(0xFF0A2430).withValues(alpha: .45),
                ),
              ),
            ),
          ),
          SafeArea(child: whatsNew ? _sheet(context) : _card(context)),
        ],
      ),
    );
  }

  Widget _spring({required Widget child, Offset from = const Offset(0, .08)}) =>
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: calm(context) ? 0 : 620),
        curve: Curves.easeOutBack,
        builder: (_, v, c) => Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: FractionalTranslation(
            translation: Offset(from.dx * (1 - v), from.dy * (1 - v)),
            child: Transform.scale(scale: .92 + .08 * v, child: c),
          ),
        ),
        child: child,
      );

  Widget _card(BuildContext context) {
    final p = widget.plan, forced = p.kind == PlanKind.forced;
    final title = p.config.title.trim().isNotEmpty
        ? p.config.title.trim()
        : (forced ? 'Please update D-JOBS' : 'Update available');
    final message = forced
        ? (p.config.message.trim().isNotEmpty
              ? p.config.message.trim()
              : 'This version of D-JOBS is no longer supported. Update to keep using the app; it only takes a minute.')
        : (p.config.message.trim().isNotEmpty
              ? p.config.message.trim()
              : 'A new version of D-JOBS is ready, with new features and fixes.');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _spring(
            child: Container(
              decoration: BoxDecoration(
                color: DJ.paper,
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 48,
                    offset: Offset(0, 14),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(forced: forced, from: p.installed, to: p.config.latest),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: djDisplay(24, color: DJ.navy),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: dj(14.5, color: DJ.mute, height: 1.45),
                        ),
                        if (p.features.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          for (final (i, f) in p.features.take(3).indexed)
                            Reveal(
                              index: i,
                              child: _FeatureRow(f: f, i: i, compact: true),
                            ),
                        ],
                        if (_storeError != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _storeError!,
                            textAlign: TextAlign.center,
                            style: dj(
                              13,
                              weight: 650,
                              color: DJ.red,
                              height: 1.4,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        DjButton(
                          _opening
                              ? 'Opening the store…'
                              : (forced ? 'Update now' : 'Update'),
                          variant: BtnVariant.gold,
                          icon: Symbols.system_update_rounded,
                          loading: _opening,
                          onPressed: _opening ? null : _update,
                        ),
                        if (!forced) ...[
                          const SizedBox(height: 6),
                          DjButton(
                            'Later',
                            variant: BtnVariant.ghost,
                            height: 46,
                            onPressed: widget.onLater,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    final p = widget.plan;
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * .92,
        ),
        child: _spring(
          from: const Offset(0, .25),
          child: Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            decoration: BoxDecoration(
              color: DJ.paper,
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 40,
                  offset: Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: DJ.line,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(26, 26, 26, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Reveal(
                          child: Text(
                            'What’s New\nin D-JOBS',
                            textAlign: TextAlign.center,
                            style: djDisplay(34, color: DJ.navy, height: 1.05),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Reveal(
                          index: 1,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: DJ.goldSoft,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Version ${p.installed}',
                                style: dj(12.5, weight: 800, color: DJ.goldInk),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        for (final (i, f) in p.features.indexed)
                          Reveal(
                            index: i + 2,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: _FeatureRow(f: f, i: i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                  child: DjButton('Continue', onPressed: widget.onDone),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.f, required this.i, this.compact = false});
  final Feature f;
  final int i;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final tone = _tone(i);
    final size = compact ? 38.0 : 48.0;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 10 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(size * .32),
            ),
            child: Icon(
              featureIcon(f.icon),
              color: tone,
              size: size * .55,
              fill: 1,
            ),
          ),
          SizedBox(width: compact ? 12 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.title,
                  style: dj(compact ? 14 : 16, weight: 800, color: DJ.navy),
                ),
                if (f.body.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    f.body,
                    style: dj(compact ? 12.5 : 14, color: DJ.mute, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The top of the update card: brand gradient, a gently pulsing rocket, the versions.
class _Hero extends StatefulWidget {
  const _Hero({required this.forced, required this.from, required this.to});
  final bool forced;
  final String from, to;
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 168,
    decoration: const BoxDecoration(gradient: DJ.heroGradient),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          top: -40,
          right: -30,
          child: _Blob(color: DJ.gold.withValues(alpha: .25), size: 150),
        ),
        Positioned(
          bottom: -50,
          left: -30,
          child: _Blob(color: DJ.brandTeal.withValues(alpha: .5), size: 170),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, c) => Transform.translate(
                offset: Offset(0, -4 * _pulse.value),
                child: c,
              ),
              child: Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .25),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  widget.forced
                      ? Symbols.shield_rounded
                      : Symbols.rocket_launch_rounded,
                  color: DJ.gold,
                  size: 38,
                  fill: 1,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.to.trim().isNotEmpty && widget.to != '0.0.0')
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${widget.from}  →  ${widget.to}',
                  style: djMono(12.5, color: DJ.cream, weight: 700),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size});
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
