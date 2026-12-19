import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/maps/markers.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Directions inside D-JOBS, Uber-style: full-screen map, your live position (blue dot),
/// the driving route to the job, and distance / time / arrival that update as you move.
Future<void> showDirections(BuildContext context, LatLng to, {String? title}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => DirectionsScreen(to: to, title: title)));

class DirectionsScreen extends StatefulWidget {
  const DirectionsScreen({super.key, required this.to, this.title});
  final LatLng to;
  final String? title;
  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  GoogleMapController? _map;
  BitmapDescriptor? _pin;
  LatLng? _me, _routedFrom;
  RouteInfo? _route;
  DateTime _routedAt = DateTime(2000);
  StreamSubscription<Position>? _live;
  bool _follow = false, _routing = false;
  String? _error;
  double? _accuracy;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Pins.home(MediaQuery.devicePixelRatioOf(context)).then((p) {
      if (mounted) setState(() => _pin = p);
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final here = await currentSpot(); // a fresh, accurate fix (asks for permission if needed)
      if (!mounted) return;
      setState(() {
        _me = here;
        _accuracy = lastFix?.accuracy;
        _error = null;
      });
      await _reroute(here);
      _fit();
      // Follow the phone as it moves.
      _live = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 8)).listen((p) {
        final now = LatLng(p.latitude, p.longitude);
        if (!mounted) return;
        setState(() {
          _me = now;
          _accuracy = p.accuracy;
        });
        if (_follow) {
          _map?.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: now, zoom: 17, tilt: 45, bearing: p.heading > 0 ? p.heading : 0)));
        }
        final from = _routedFrom;
        final moved = from == null ? 1e9 : Geolocator.distanceBetween(from.latitude, from.longitude, now.latitude, now.longitude);
        if (moved > 80 || DateTime.now().difference(_routedAt) > const Duration(seconds: 45)) _reroute(now);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is String ? e : 'We couldn’t find your location. Turn on GPS and try again.');
    }
  }

  Future<void> _reroute(LatLng from) async {
    if (_routing) return;
    _routing = true;
    try {
      final r = await Geo.route(from, widget.to);
      if (!mounted) return;
      setState(() {
        _route = r;
        _routedFrom = from;
        _routedAt = DateTime.now();
      });
    } finally {
      _routing = false;
    }
  }

  void _fit() {
    final me = _me;
    if (me == null || _map == null) return;
    final pts = [me, widget.to, ...?_route?.points];
    final sw = LatLng(pts.map((p) => p.latitude).reduce(math.min), pts.map((p) => p.longitude).reduce(math.min));
    final ne = LatLng(pts.map((p) => p.latitude).reduce(math.max), pts.map((p) => p.longitude).reduce(math.max));
    _map!.animateCamera(CameraUpdate.newLatLngBounds(LatLngBounds(southwest: sw, northeast: ne), 70));
  }

  void _toggleFollow() {
    HapticFeedback.selectionClick();
    setState(() => _follow = !_follow);
    final me = _me;
    if (_follow && me != null) {
      _map?.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: me, zoom: 17, tilt: 45)));
    } else {
      _fit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _route;
    final pad = MediaQuery.paddingOf(context);
    final minutes = r == null ? null : (r.seconds / 60).ceil();
    final km = r == null ? null : r.meters / 1000;
    final arrive = minutes == null ? null : DateFormat('HH:mm').format(DateTime.now().add(Duration(minutes: minutes)));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: DJ.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: DjMap(
                target: widget.to,
                zoom: 14,
                myLocation: true,
                padding: EdgeInsets.only(top: pad.top + 60, bottom: 210),
                onCreated: (c) {
                  _map = c;
                  _fit();
                },
                markers: {if (_pin != null) Marker(markerId: const MarkerId('job'), position: widget.to, icon: _pin!, anchor: const Offset(.5, 1))},
                polylines: {
                  if (r != null) ...[
                    Polyline(polylineId: const PolylineId('halo'), points: r.points, color: Colors.white, width: 9, zIndex: 1),
                    Polyline(polylineId: const PolylineId('route'), points: r.points, color: DJ.teal, width: 6, zIndex: 2),
                  ],
                },
              ),
            ),
            // back
            Positioned(
              top: pad.top + 10,
              left: 14,
              child: _Round(icon: Symbols.arrow_back_rounded, onTap: () => Navigator.pop(context)),
            ),
            // follow me / show whole route
            Positioned(
              right: 14,
              bottom: 226 + pad.bottom,
              child: _Round(icon: _follow ? Symbols.zoom_out_map_rounded : Symbols.navigation_rounded, onTap: _toggleFollow, active: _follow),
            ),
            // trip card
            Positioned(
              left: 12,
              right: 12,
              bottom: 12 + pad.bottom,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(24), boxShadow: DJ.lift()),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      Text(_error!, style: dj(14, color: DJ.red, height: 1.4)),
                      const SizedBox(height: 10),
                      DjButton('Try again', icon: Symbols.my_location_rounded, height: 46, onPressed: () {
                        setState(() => _error = null);
                        _start();
                      }),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(minutes == null ? '…' : '$minutes min', style: djDisplay(30, color: DJ.teal)),
                          const SizedBox(width: 10),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(km == null ? 'Finding your route' : '${km.toStringAsFixed(1)} km', style: dj(15, weight: 700, color: DJ.mute)),
                          ),
                          const Spacer(),
                          if (arrive != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text('Arrive $arrive', style: dj(13.5, weight: 700)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Symbols.location_on_rounded, size: 17, fill: 1, color: DJ.gold),
                          const SizedBox(width: 6),
                          Expanded(child: Text(widget.title ?? 'The job', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14, weight: 650))),
                        ],
                      ),
                      if (_accuracy != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _me == null ? 'Finding you…' : 'Your location is live · accurate to ±${_accuracy!.round()} m',
                          style: dj(12, color: DJ.mute),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DjButton(
                              _follow ? 'Show whole route' : 'Start · follow me',
                              icon: _follow ? Symbols.route_rounded : Symbols.navigation_rounded,
                              height: 46,
                              onPressed: _me == null ? null : _toggleFollow,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => openDirections(widget.to),
                        child: Text('Voice directions in Google Maps', style: dj(12.5, weight: 650, color: DJ.mute)),
                      ),
                    ],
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

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.onTap, this.active = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => Material(
    color: active ? DJ.teal : DJ.white,
    shape: const CircleBorder(),
    elevation: 3,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(12), child: Icon(icon, color: active ? Colors.white : DJ.navy)),
    ),
  );
}
