import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/auth/auth_widgets.dart';

class AddAddressScreen extends StatefulWidget {
  AddAddressScreen({super.key, this.firstTime = false, this.pickOnly = false, this.title});
  final bool firstTime;
  final String? title;

  /// For one booking: returns the chosen spot instead of changing the saved address.
  final bool pickOnly;
  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  late final AuthStore _auth = context.read<AuthStore>();
  late final _line = TextEditingController(text: _auth.address?.line ?? '');
  late final _area = TextEditingController(text: _auth.address?.area ?? '');
  late final _gps = TextEditingController(text: _auth.address?.gps ?? '');
  late String _label = _auth.address?.label ?? 'Home';
  late final LatLng _start = _auth.address?.lat != null
      ? LatLng(_auth.address!.lat!, _auth.address!.lng!)
      : (_auth.address != null ? pinFor(_auth.address!.area) : accra);
  final _picker = GlobalKey<AddressPickerState>();
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  List<PlaceHit> _hits = const [];
  bool _searching = false;
  Timer? _debounce;
  String _session = _newSession();
  int _filled = 0; // bumps to flash the fields we fill in for you
  bool _locating = false;
  LatLng? _selectedAt;

  static String _newSession() {
    final r = math.Random();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  bool get _ok => _line.text.trim().length > 3 && _area.text.trim().length > 2;
  bool get _gpsOk => _gps.text.isEmpty || RegExp(r'^[A-Z]{2}-\d{3,4}-\d{4}$').hasMatch(_gps.text.trim().toUpperCase());

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _fill(Spot s) {
    setState(() {
      if (s.line.isNotEmpty) _line.text = s.line;
      if (s.area.isNotEmpty) _area.text = s.area;
      _selectedAt = s.at;
      _filled++;
    });
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _hits = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      final hits = await Geo.search(q, near: _picker.currentState?.spot ?? _start, session: _session);
      if (!mounted || _query.text != q) return;
      setState(() {
        _hits = hits;
        _searching = false;
      });
    });
  }

  Future<void> _pick(PlaceHit h) async {
    _searchFocus.unfocus();
    setState(() {
      _hits = const [];
      _query.text = h.title;
    });
    final s = await Geo.place(h.id, session: _session);
    _session = _newSession(); // a session ends with the details call
    if (!mounted || s == null) return;
    _fill(Spot(s.at, h.title, s.area.isNotEmpty ? s.area : h.subtitle));
    await _picker.currentState?.flyTo(s.at, known: s);
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(m)));

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final at = await currentSpot();
      final spot = await Geo.reverse(at);
      if (!mounted) return;
      setState(() {
        _selectedAt = at;
        _line.text = spot?.line ?? '';
        _area.text = spot?.area ?? '';
        _gps.clear();
        _filled++;
      });
      if (spot == null || spot.line.isEmpty || spot.area.isEmpty) {
        _say('Location found. Add any missing house, street or area details.');
      }
    } catch (e) {
      if (mounted) {
        _say(e is String ? e : 'Couldn’t get your location. Check location access and try again.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _save() {
    final at = _selectedAt ?? (_auth.address?.lat != null ? _start : null);
    final a = Address(label: _label, line: _line.text.trim(), area: _area.text.trim(), gps: _gps.text.trim().toUpperCase(), lat: at?.latitude, lng: at?.longitude);
    if (widget.pickOnly) return Navigator.pop(context, a);
    _auth.saveAddress(a);
    if (!widget.firstTime) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final first = _auth.user?.first ?? '';
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Service address',
              onBack: widget.firstTime ? null : () => Navigator.pop(context),
              trailing: widget.firstTime
                  ? Tap(
                      onTap: () => context.read<AuthStore>().signOut(),
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Sign out', style: dj(14, weight: 700, color: DJ.mute)),
                      ),
                    )
                  : null,
            ),
            Expanded(
              // Not a ListView: that would drop the map (and where you put the pin) when the keyboard scrolls it away.
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(22, 6, 22, 24),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.title != null ? widget.title! : widget.pickOnly ? 'Where is this job?' : (widget.firstTime ? 'Akwaaba, $first! Add your first service address' : 'Add a service address'), style: h2Style),
                    SizedBox(height: 8),
                    Text(
                      mapsOn ? 'Search, or drag the map until the pin sits on your gate.' : 'Choose where you’d like artisans to come for this job.',
                      style: leadStyle,
                    ),
                    SizedBox(height: 18),
                    if (mapsOn) ...[
                      _SearchBox(controller: _query, focus: _searchFocus, busy: _searching, onChanged: _onQuery),
                      AnimatedSize(
                        duration: Duration(milliseconds: calm(context) ? 0 : 320),
                        curve: DJ.sheetCurve,
                        alignment: Alignment.topCenter,
                        child: _hits.isEmpty
                            ? SizedBox(width: double.infinity, height: 12)
                            : Container(
                                margin: EdgeInsets.fromLTRB(0, 8, 0, 12),
                                decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(18), boxShadow: DJ.lift()),
                                child: Column(
                                  children: [
                                    for (final (i, h) in _hits.take(5).indexed)
                                      Reveal(
                                        key: ValueKey(h.id),
                                        index: i,
                                        from: Offset(0, 10),
                                        child: _HitRow(hit: h, last: i == math.min(_hits.length, 5) - 1, onTap: () => _pick(h)),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                      AddressPicker(key: _picker, start: _start, height: 270, onSpot: _fill, onError: _say),
                    ] else
                      MapBox(
                        height: 170,
                        children: [
                          Align(alignment: Alignment(0, -.25), child: PinIcon(size: 44)),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Tap(
                              onTap: _locating ? null : _useCurrentLocation,
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(10), boxShadow: DJ.floating),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_locating) Spinner(size: 14) else Icon(Symbols.my_location_rounded, size: 16),
                                    SizedBox(width: 6),
                                    Text(_locating ? 'Locating…' : 'Use my location', style: dj(12.5, weight: 650)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    SizedBox(height: 20),
                    _Flash(
                      tick: _filled,
                      child: DjField(
                        label: 'House / street',
                        child: DjInput(
                          controller: _line,
                          hint: 'e.g. house number and street',
                          prefixIcon: Symbols.home_rounded,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ),
                    _Flash(
                      tick: _filled,
                      delay: 90,
                      child: DjField(
                        label: 'Area',
                        helper: 'You can save home, office or rental addresses for faster booking.',
                        child: DjInput(
                          controller: _area,
                          hint: 'e.g. East Legon, Accra',
                          prefixIcon: Symbols.location_city_rounded,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ),
                    DjField(
                      label: 'GhanaPost GPS (optional)',
                      child: DjInput(
                        controller: _gps,
                        hint: 'GA-492-7731',
                        mono: true,
                        error: _gpsOk ? null : 'Format: GA-492-7731',
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final l in ['Home', 'Office', 'Rental'])
                          DjChip(
                            l,
                            active: _label == l,
                            icon: {'Home': Symbols.home_rounded, 'Office': Symbols.work_rounded, 'Rental': Symbols.key_rounded}[l],
                            onTap: () => setState(() => _label = l),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            FooterBar(child: DjButton(widget.pickOnly ? 'Use this location' : 'Save address', icon: widget.pickOnly ? Symbols.pin_drop_rounded : null, onPressed: _ok && _gpsOk ? _save : null)),
          ],
        ),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.focus, required this.busy, required this.onChanged});
  final TextEditingController controller;
  final FocusNode focus;
  final bool busy;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(16), boxShadow: DJ.liftSm()),
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(Symbols.search_rounded, size: 21, color: DJ.mute),
          SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: dj(15.5, weight: 600),
              cursorColor: DJ.teal,
              decoration: InputDecoration.collapsed(
                hintText: 'Search street, estate or landmark',
                hintStyle: dj(15, color: DJ.faint),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: Duration(milliseconds: 200),
            child: busy
                ? Spinner(key: ValueKey(1), size: 16, color: DJ.teal)
                : controller.text.isEmpty
                ? SizedBox(key: ValueKey(0))
                : Tap(
                    key: ValueKey(2),
                    onTap: () {
                      controller.clear();
                      onChanged('');
                    },
                    child: Icon(Symbols.close_rounded, size: 19, color: DJ.mute),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HitRow extends StatelessWidget {
  const _HitRow({required this.hit, required this.last, required this.onTap});
  final PlaceHit hit;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: DJ.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(10)),
              child: Icon(Symbols.location_on_rounded, size: 19, fill: 1, color: DJ.teal),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14.5, weight: 700)),
                  if (hit.subtitle.isNotEmpty)
                    Text(
                      hit.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: dj(12.5, color: DJ.mute),
                    ),
                ],
              ),
            ),
            Icon(Symbols.north_west_rounded, size: 17, color: DJ.faint),
          ],
        ),
      ),
    );
  }
}

/// A soft teal glow that sweeps over a field when we fill it in for you.
class _Flash extends StatelessWidget {
  const _Flash({required this.tick, required this.child, this.delay = 0});
  final int tick, delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (tick == 0 || calm(context)) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(tick),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 900 + delay),
      builder: (context, t, c) {
        final k = ((t * (900 + delay) - delay) / 900).clamp(0.0, 1.0);
        final glow = math.sin(k * math.pi);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: DJ.teal.withValues(alpha: .22 * glow),
                blurRadius: 18 * glow,
                spreadRadius: 1,
              ),
            ],
          ),
          child: c,
        );
      },
      child: child,
    );
  }
}
