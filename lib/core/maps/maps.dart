import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:djobs/core/maps/geo.dart';
import 'package:djobs/core/maps/directions_screen.dart' show showDirections;
import 'package:djobs/core/maps/map_style.dart';
import 'package:djobs/core/maps/markers.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

export 'package:djobs/core/maps/geo.dart';
export 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
export 'package:djobs/core/maps/directions_screen.dart' show showDirections;

/// Opens turn-by-turn directions in Google Maps (app if installed, else web).
Future<void> openDirections(LatLng to) async {
  final nav = Uri.parse('google.navigation:q=${to.latitude},${to.longitude}&mode=d');
  final web = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${to.latitude},${to.longitude}&travelmode=driving');
  if (defaultTargetPlatform == TargetPlatform.android && await canLaunchUrl(nav)) {
    await launchUrl(nav);
  } else {
    await launchUrl(web, mode: LaunchMode.externalApplication);
  }
}

/// Where the device is, asking for permission if needed. Throws a friendly message.
/// Location can't work in this copy of the app (e.g. a Samsung Dual App copy).
const dualAppLocation = 'This copy of D-JOBS can’t use your location. If it’s a Samsung Dual App copy, open the main D-JOBS app instead.';

Future<LatLng> currentSpot() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw 'Turn on location (GPS) on your phone, then try again.';
  LocationPermission p;
  try {
    p = await Geolocator.checkPermission();
  } on PermissionDefinitionsNotFoundException {
    // Seen in Samsung "Dual App" copies: the copy can't read its own permissions.
    throw dualAppLocation;
  }
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied) throw 'Allow location so we can find your address.';
  if (p == LocationPermission.deniedForever) throw 'Location is blocked for D-JOBS. Allow it in your phone settings.';
  // "Approximate location" only gives a spot a kilometre or more away.
  if (await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced) throw preciseOff;
  final pos = await freshFix();
  lastFix = pos;
  return LatLng(pos.latitude, pos.longitude);
}

/// Shown when the phone only shares an approximate location with D-JOBS.
const preciseOff = 'Turn on “Precise location” for D-JOBS (Settings → Apps → D-JOBS → Permissions → Location), so we get your exact spot.';

/// The last good fix, with its accuracy (metres), for showing "accurate to ±12 m".
Position? lastFix;

/// A fresh GPS fix, not the first rough one: listens until it is accurate to [goodMeters]
/// or [wait] runs out, then returns the best seen. Never a stale cached position.
Future<Position> freshFix({double goodMeters = 30, Duration wait = const Duration(seconds: 15)}) async {
  Position? best;
  final done = Completer<Position>();
  late final StreamSubscription<Position> sub;
  final timer = Timer(wait, () {
    if (done.isCompleted) return;
    best != null ? done.complete(best) : done.completeError(TimeoutException('no fix'));
  });
  sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0)).listen(
    (p) {
      if (best == null || p.accuracy < best!.accuracy) best = p;
      if (p.accuracy <= goodMeters && !done.isCompleted) done.complete(p);
    },
    onError: (Object e) {
      if (!done.isCompleted) best != null ? done.complete(best) : done.completeError(e);
    },
  );
  try {
    return await done.future;
  } finally {
    timer.cancel();
    await sub.cancel();
  }
}

/// The artisan's position for going online: a fresh fix, else the phone's last one.
Future<LatLng> artisanSpot() async {
  try {
    return await currentSpot();
  } on TimeoutException {
    final last = await Geolocator.getLastKnownPosition();
    if (last != null) return LatLng(last.latitude, last.longitude);
    throw 'We can’t find your location. Go near a window or outside, then try again.';
  }
}

/// The D-JOBS styled Google map. Fades in over the drawn placeholder, so it never flashes grey.
class DjMap extends StatefulWidget {
  const DjMap({
    super.key,
    required this.target,
    this.zoom = 15,
    this.markers = const {},
    this.polylines = const {},
    this.onCreated,
    this.onMoveStarted,
    this.onMove,
    this.onIdle,
    this.interactive = true,
    this.myLocation = false,
    this.padding = EdgeInsets.zero,
  });
  final LatLng target;
  final double zoom;
  final Set<Marker> markers;
  final Set<Polyline> polylines;
  final ValueChanged<GoogleMapController>? onCreated;
  final VoidCallback? onMoveStarted, onIdle;
  final ValueChanged<CameraPosition>? onMove;
  final bool interactive;
  final EdgeInsets padding;

  /// Show the phone's live position (the blue dot).
  final bool myLocation;

  @override
  State<DjMap> createState() => _DjMapState();
}

class _DjMapState extends State<DjMap> {
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: GoogleMap(
            initialCameraPosition: CameraPosition(target: widget.target, zoom: widget.zoom),
            style: DJ.isDark ? mapStyleDark : mapStyleLight,
            markers: widget.markers,
            polylines: widget.polylines,
            padding: widget.padding,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            myLocationEnabled: widget.myLocation,
            myLocationButtonEnabled: false,
            compassEnabled: false,
            buildingsEnabled: true,
            indoorViewEnabled: false,
            trafficEnabled: false,
            rotateGesturesEnabled: widget.interactive,
            scrollGesturesEnabled: widget.interactive,
            zoomGesturesEnabled: widget.interactive,
            tiltGesturesEnabled: widget.interactive,
            gestureRecognizers: widget.interactive ? {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())} : const {},
            onMapCreated: (c) {
              widget.onCreated?.call(c);
              Future.delayed(const Duration(milliseconds: 380), () {
                if (mounted) setState(() => _ready = true);
              });
            },
            onCameraMoveStarted: widget.onMoveStarted,
            onCameraMove: widget.onMove,
            onCameraIdle: widget.onIdle,
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _ready ? 0 : 1,
              duration: Duration(milliseconds: calm(context) ? 0 : 420),
              curve: Curves.easeOut,
              child: MapBox(height: double.infinity),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Address picker ─────────────────────────────

/// Drag the map under a fixed pin. The pin lifts while you move and drops with a
/// little bounce when you let go; then we look up the address under it.
class AddressPicker extends StatefulWidget {
  const AddressPicker({super.key, required this.start, this.height = 260, this.resolveStart = false, required this.onSpot, this.onError});
  final LatLng start;
  final double height;
  final bool resolveStart;
  final ValueChanged<Spot> onSpot;
  final ValueChanged<String>? onError;

  @override
  State<AddressPicker> createState() => AddressPickerState();
}

class AddressPickerState extends State<AddressPicker> with TickerProviderStateMixin {
  GoogleMapController? _map;
  late LatLng _at = widget.start;
  bool _lifted = false, _resolving = false, _locating = false, _userMoved = false;
  bool _skipNext = false;
  String? _label;
  int _ask = 0;

  late final _lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), reverseDuration: const Duration(milliseconds: 620));
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void initState() {
    super.initState();
    _skipNext = !widget.resolveStart;
  }

  @override
  void dispose() {
    _lift.dispose();
    _pulse.dispose();
    super.dispose();
  }

  LatLng get spot => _at;

  /// Fly the camera to [to]. If [known] is given we already have its address.
  Future<void> flyTo(LatLng to, {Spot? known, double zoom = 17}) async {
    if (known != null) {
      _skipNext = true;
      setState(() => _label = known.area.isNotEmpty ? known.area : known.line);
    }
    await _map?.animateCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: to, zoom: zoom, tilt: 35)),
      duration: Duration(milliseconds: calm(context) ? 1 : 1100),
    );
  }

  Future<void> useMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final here = await currentSpot();
      _userMoved = true;
      _at = here;
      // Fill the address now: if the camera is already here it won't move, and the
      // "map stopped" callback that normally fills it never fires.
      setState(() => _resolving = true);
      final s = await Geo.reverse(here);
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _label = s == null ? 'Pin is here' : (s.area.isNotEmpty ? s.area : s.line);
      });
      if (s != null) {
        widget.onSpot(s);
      } else {
        widget.onError?.call('Found you, but not the street name. Type the address below.');
      }
      await flyTo(here, known: s, zoom: 17.5);
      // flyTo skips the next "map stopped" lookup; if the camera didn't move, clear that.
      Future.delayed(const Duration(milliseconds: 1600), () => _skipNext = false);
    } catch (e) {
      widget.onError?.call(e is String ? e : 'Couldn’t get your location. Try again.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _moveStarted() {
    _lift.forward();
    setState(() => _lifted = true);
  }

  Future<void> _idle() async {
    _lift.reverse();
    setState(() => _lifted = false);
    if (_skipNext) {
      _skipNext = false;
      return;
    }
    final ask = ++_ask;
    setState(() => _resolving = true);
    final s = await Geo.reverse(_at);
    if (!mounted || ask != _ask) return;
    setState(() {
      _resolving = false;
      _label = s == null ? null : (s.area.isNotEmpty ? s.area : s.line);
    });
    if (s != null) widget.onSpot(s);
  }

  @override
  Widget build(BuildContext context) {
    final bubble = _lifted
        ? _Bubble(key: const ValueKey('lift'), text: 'Release to set the pin')
        : _resolving
        ? _Bubble(key: const ValueKey('find'), text: 'Finding address…', busy: true)
        : _Bubble(key: ValueKey('l$_label'), text: _label ?? (_userMoved ? 'Pin is here' : 'Drag the map to your gate'));
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: DjMap(
                target: widget.start,
                zoom: 16.5,
                onCreated: (c) => _map = c,
                onMoveStarted: () {
                  _userMoved = true;
                  _moveStarted();
                },
                onMove: (p) => _at = p.target,
                onIdle: _idle,
              ),
            ),
            // pulse + pin + bubble, tip exactly at the map centre
            IgnorePointer(
              child: Center(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_lift, _pulse]),
                  builder: (context, _) {
                    final up = Curves.easeOutCubic.transform(_lift.value);
                    final drop = _lift.status == AnimationStatus.reverse ? Curves.elasticOut.transform(1 - _lift.value) : 1.0;
                    final lift = _lift.status == AnimationStatus.reverse ? 18 * (1 - drop) : 18 * up;
                    final p = _pulse.value;
                    return SizedBox(
                      width: 220,
                      height: 150,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          // ground pulse (hidden while lifted)
                          Positioned(
                            top: 75 - (28 + 40 * p) / 2,
                            child: Opacity(
                              opacity: (1 - p) * (1 - up) * .55,
                              child: Container(
                                width: 28 + 40 * p,
                                height: 28 + 40 * p,
                                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DJ.teal, width: 2)),
                              ),
                            ),
                          ),
                          // shadow under the tip
                          Positioned(
                            top: 75 - 3,
                            child: Container(
                              width: 14 - 6 * up,
                              height: 6 - 2 * up,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: .28 - .14 * up),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          // the pin; its tip sits on the centre
                          Positioned(
                            top: 75 - 50 - lift,
                            child: _PinShape(),
                          ),
                          Positioned(
                            top: 75 - 50 - lift - 42,
                            child: AnimatedSwitcher(
                              duration: Duration(milliseconds: calm(context) ? 0 : 260),
                              transitionBuilder: (c, a) => FadeTransition(
                                opacity: a,
                                child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: c),
                              ),
                              child: bubble,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: _Chip(
                icon: Symbols.my_location_rounded,
                text: _locating ? 'Locating…' : 'Use my location',
                busy: _locating,
                onTap: useMyLocation,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinShape extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 50,
    child: CustomPaint(
      painter: _PinPainter(),
      child: Align(
        alignment: const Alignment(0, -.42),
        child: Icon(Symbols.home_rounded, size: 19, fill: 1, color: Colors.white),
      ),
    ),
  );
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, r = s.width / 2 - 2, cy = r + 2;
    final drop = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r))
      ..moveTo(cx - r * .62, cy + r * .78)
      ..quadraticBezierTo(cx, cy + r * 1.55, cx, s.height)
      ..quadraticBezierTo(cx, cy + r * 1.55, cx + r * .62, cy + r * .78)
      ..close();
    c.drawPath(drop.shift(const Offset(0, 2)), Paint()..color = const Color(0x38000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    c.drawPath(drop, Paint()..color = DJ.brandNavy);
    c.drawCircle(Offset(cx, cy), r - 3, Paint()..color = DJ.gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.text, this.busy = false});
  final String text;
  final bool busy;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 210),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(color: DJ.navy, borderRadius: BorderRadius.circular(12), boxShadow: DJ.floating),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy) ...[Spinner(size: 12, color: DJ.paper), const SizedBox(width: 7)],
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, weight: 700, color: DJ.paper)),
        ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text, this.busy = false, this.onTap});
  final IconData icon;
  final String text;
  final bool busy;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: busy ? null : onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(12), boxShadow: DJ.floating),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: busy ? Spinner(key: const ValueKey(1), size: 15, color: DJ.teal) : Icon(icon, key: const ValueKey(0), size: 17, color: DJ.teal, fill: 1),
          ),
          const SizedBox(width: 7),
          Text(text, style: dj(13, weight: 700)),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Live route ─────────────────────────────

/// The artisan's trip to the customer: real road route, drawn in on first load,
/// with the artisan's photo gliding along it as the job moves on.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.from,
    required this.to,
    required this.progress,
    required this.personId,
    required this.initials,
    required this.tone,
    this.height = 220,
    this.overlay = const [],
    this.onRoute,
    this.onTap,
  });

  /// Tap anywhere on the map (e.g. to open full-screen directions).
  final VoidCallback? onTap;
  final LatLng from, to;

  /// 0 = still at the start, 1 = at the gate.
  final double progress;
  final String personId, initials;
  final Color tone;
  final double height;
  final List<Widget> overlay;
  final ValueChanged<RouteInfo>? onRoute;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> with TickerProviderStateMixin {
  GoogleMapController? _map;
  RouteInfo? _route;
  BitmapDescriptor? _home, _person, _start;
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late double _from = widget.progress, _to = widget.progress;
  bool _framed = false;

  double get _shown => _from + (_to - _from) * Curves.easeInOutCubic.transform(_move.value);

  @override
  void initState() {
    super.initState();
    _draw.addListener(() => setState(() {}));
    _move.addListener(() => setState(() {}));
    _load();
  }

  Future<void> _load() async {
    final r = await Geo.route(widget.from, widget.to);
    if (!mounted) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final pins = await Future.wait([Pins.home(dpr), Pins.person(widget.personId, widget.initials, widget.tone, dpr), Pins.start(dpr)]);
    if (!mounted) return;
    setState(() {
      _route = r;
      _home = pins[0];
      _person = pins[1];
      _start = pins[2];
    });
    widget.onRoute?.call(r);
    _frame();
  }

  Future<void> _frame() async {
    if (_map == null || _route == null || _framed) return;
    _framed = true;
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    await _map!.animateCamera(CameraUpdate.newLatLngBounds(Geo.bounds([..._route!.points, widget.to]), 56), duration: Duration(milliseconds: calm(context) ? 1 : 900));
    if (!mounted) return;
    calm(context) ? _draw.value = 1 : _draw.forward();
    if (widget.progress >= 1) _closeUp();
  }

  void _closeUp() {
    _map?.animateCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: widget.to, zoom: 17, tilt: 40)),
      duration: Duration(milliseconds: calm(context) ? 1 : 1400),
    );
  }

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      _from = _shown;
      _to = widget.progress;
      calm(context) ? _move.value = 1 : _move.forward(from: 0);
      if (widget.progress >= 1) {
        Future.delayed(_move.duration!, () => mounted ? _closeUp() : null);
      }
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _route;
    final markers = <Marker>{};
    final lines = <Polyline>{};
    if (r != null && _home != null) {
      final drawn = Geo.split(r.points, Curves.easeInOutCubic.transform(_draw.value)).$1;
      final at = _shown;
      final (done, left) = Geo.split(drawn, at);
      lines
        ..add(Polyline(polylineId: const PolylineId('halo'), points: drawn, color: Colors.white.withValues(alpha: DJ.isDark ? .08 : .9), width: 10, zIndex: 0))
        ..add(
          Polyline(
            polylineId: const PolylineId('done'),
            points: done,
            color: DJ.isDark ? const Color(0xFF4B5563) : const Color(0xFFB8BEC6),
            width: 5,
            zIndex: 1,
            patterns: [PatternItem.dot, PatternItem.gap(8)],
          ),
        )
        ..add(Polyline(polylineId: const PolylineId('left'), points: left, color: DJ.brandTeal, width: 6, zIndex: 2, jointType: JointType.round));
      markers
        ..add(Marker(markerId: const MarkerId('start'), position: r.points.first, icon: _start!, anchor: const Offset(.5, .5), zIndexInt: 1))
        ..add(Marker(markerId: const MarkerId('home'), position: widget.to, icon: _home!, anchor: const Offset(.5, 1), zIndexInt: 2))
        ..add(
          Marker(
            markerId: const MarkerId('artisan'),
            position: Geo.along(r.points, math.min(at, .985)),
            icon: _person!,
            anchor: const Offset(.5, .5),
            zIndexInt: 3,
          ),
        );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: DjMap(
                target: Geo.along([widget.from, widget.to], .5),
                zoom: 13,
                markers: markers,
                polylines: lines,
                onCreated: (c) {
                  _map = c;
                  _frame();
                },
              ),
            ),
            if (widget.onTap != null) Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap)),
            ...widget.overlay,
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Job site preview ─────────────────────────────

/// A still map of the job site with a Directions button.
class SpotMap extends StatefulWidget {
  const SpotMap({super.key, required this.at, this.height = 140, this.title});
  final LatLng at;
  final String? title;
  final double height;
  @override
  State<SpotMap> createState() => _SpotMapState();
}

class _SpotMapState extends State<SpotMap> {
  BitmapDescriptor? _pin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Pins.home(MediaQuery.devicePixelRatioOf(context)).then((p) {
      if (mounted) setState(() => _pin = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: DjMap(
                target: widget.at,
                zoom: 15.2,
                interactive: false,
                markers: {if (_pin != null) Marker(markerId: const MarkerId('site'), position: widget.at, icon: _pin!, anchor: const Offset(.5, 1))},
              ),
            ),
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => showDirections(context, widget.at, title: widget.title))),
            Positioned(
              right: 10,
              bottom: 10,
              child: _Chip(icon: Symbols.directions_rounded, text: 'Directions', onTap: () => showDirections(context, widget.at, title: widget.title)),
            ),
          ],
        ),
      ),
    );
  }
}
