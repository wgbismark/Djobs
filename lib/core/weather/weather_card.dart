import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

IconData skyIcon(Sky s, {bool day = true}) => switch (s) {
  Sky.clear => day ? Symbols.sunny_rounded : Symbols.bedtime_rounded,
  Sky.cloudy => day ? Symbols.partly_cloudy_day_rounded : Symbols.partly_cloudy_night_rounded,
  Sky.rain => Symbols.rainy_rounded,
  Sky.storm => Symbols.thunderstorm_rounded,
  Sky.wind => Symbols.air_rounded,
};

String weatherDayName(DateTime d) {
  final n = DateTime.now(), days = DateTime(d.year, d.month, d.day).difference(DateTime(n.year, n.month, n.day)).inDays;
  return days == 0 ? 'today' : (days == 1 ? 'tomorrow' : DateFormat('EEEE').format(d));
}

/// The weather at the service address. Sits beside a booking and never blocks it:
/// hidden without an address, and a quiet "Try again" if it can't load.
class WeatherCard extends StatefulWidget {
  const WeatherCard({super.key, required this.address, this.category, this.urgency, this.compact = false});
  final Address? address;
  final String? category, urgency;

  /// One line; tap for the week.
  final bool compact;

  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<WeatherCard> {
  WeatherReport? _w;
  bool _failed = false, _nowhere = false;
  int _ask = 0;

  static String _where(Address? a) => a == null ? '' : '${a.lat},${a.lng},${a.line},${a.area}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WeatherCard old) {
    super.didUpdateWidget(old);
    if (_where(old.address) != _where(widget.address)) _load();
  }

  Future<void> _load() async {
    final a = widget.address, ask = ++_ask;
    if (a == null || !Weather.enabled) return;
    setState(() {
      _w = null;
      _failed = _nowhere = false;
    });
    try {
      final at = a.lat != null ? LatLng(a.lat!, a.lng!) : await Geo.find('${a.line}, ${a.area}');
      if (!mounted || ask != _ask) return;
      if (at == null) return setState(() => _nowhere = true);
      final w = await Weather.at(at);
      if (mounted && ask == _ask) setState(() => _w = w);
    } catch (_) {
      if (mounted && ask == _ask) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.address == null || !Weather.enabled || _nowhere) return const SizedBox.shrink();
    final w = _w;
    return AnimatedSwitcher(
      duration: Duration(milliseconds: calm(context) ? 0 : 420),
      switchInCurve: DJ.sheetCurve,
      child: _failed
          ? _Failed(key: const ValueKey('f'), onRetry: _load)
          : w == null
          ? Shimmer(key: const ValueKey('l'), height: widget.compact ? 62 : 190, radius: 22)
          : widget.compact
          ? _Strip(key: const ValueKey('s'), w: w, area: widget.address!.area)
          : _Full(key: const ValueKey('c'), w: w, area: widget.address!.area, category: widget.category, urgency: widget.urgency),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({super.key, required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        Icon(Symbols.cloud_off_rounded, size: 20, color: DJ.mute),
        const SizedBox(width: 10),
        Expanded(child: Text('Weather isn’t available right now', style: dj(13.5, color: DJ.mute))),
        Tap(
          onTap: onRetry,
          child: Padding(padding: const EdgeInsets.all(10), child: Text('Try again', style: dj(13.5, weight: 750, color: DJ.teal))),
        ),
      ],
    ),
  );
}

List<Color> _colors(WeatherReport w) => !w.day
    ? const [Color(0xFF1B2545), Color(0xFF0C1226)]
    : switch (w.sky) {
        Sky.clear => const [Color(0xFF1769AA), Color(0xFF0E4A7E)],
        Sky.storm => const [Color(0xFF3B4560), Color(0xFF1E2538)],
        Sky.rain => const [Color(0xFF33617D), Color(0xFF1E3F55)],
        _ => const [Color(0xFF3F6C8C), Color(0xFF28485F)],
      };

/// Home: one line, tap for the week.
class _Strip extends StatelessWidget {
  const _Strip({super.key, required this.w, required this.area});
  final WeatherReport w;
  final String area;

  @override
  Widget build(BuildContext context) {
    final rain = w.days.isEmpty ? w.rain : math.max(w.rain, w.days.first.rain);
    return Semantics(
      button: true,
      label: 'Weather in $area: ${w.temp} degrees, ${w.text}, $rain percent chance of rain today. See the week',
      excludeSemantics: true,
      child: Tap(
        onTap: () => showDjSheet<void>(context, scroll: true, builder: (_) => _Full(w: w, area: area)),
        child: _SkyBox(
          w: w,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(skyIcon(w.sky, day: w.day), color: w.sky == Sky.clear ? const Color(0xFFFFD166) : Colors.white, fill: 1, size: 28),
              const SizedBox(width: 12),
              Text('${w.temp}°', style: dj(22, weight: 800, color: Colors.white)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13.5, weight: 700, color: Colors.white)),
                    Text('$rain% rain · Google Maps', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12, color: Colors.white.withValues(alpha: .82))),
                  ],
                ),
              ),
              Icon(Symbols.chevron_right_rounded, color: Colors.white.withValues(alpha: .8)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Full extends StatelessWidget {
  const _Full({super.key, required this.w, required this.area, this.category, this.urgency});
  final WeatherReport w;
  final String area;
  final String? category, urgency;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: .82);
    final pick = urgency == 'This week' || urgency == 'Flexible' ? w.driest?.date : (urgency == null || w.days.isEmpty ? null : w.days.first.date);
    final tip = weatherTip(w, category: category, urgency: urgency, dayName: weatherDayName);
    return _SkyBox(
      w: w,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(area, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13, weight: 700, color: soft)),
                    const SizedBox(height: 2),
                    CountUp(w.temp.toDouble(), format: (v) => '${v.round()}°', style: djDisplay(44, color: Colors.white)),
                    Text('${w.text} · feels like ${w.feels}°', style: dj(13.5, weight: 600, color: Colors.white)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(skyIcon(w.sky, day: w.day), color: w.sky == Sky.clear ? const Color(0xFFFFD166) : Colors.white, fill: 1, size: 54),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: Duration(milliseconds: calm(context) ? 0 : 280),
            child: Container(
              key: ValueKey(tip),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
              child: Text(tip, style: dj(13.5, weight: 650, color: Colors.white, height: 1.4)),
            ),
          ),
          if (w.days.length > 1) ...[
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, d) in w.days.indexed)
                    Semantics(
                      label: '${weatherDayName(d.date)}: up to ${d.max} degrees, ${d.rain} percent chance of rain',
                      excludeSemantics: true,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        width: 62,
                        margin: EdgeInsets.only(right: i == w.days.length - 1 ? 0 : 6),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: d.date == pick ? .26 : .08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: d.date == pick ? .85 : 0), width: 1.5),
                        ),
                        child: Column(
                          children: [
                            Text(i == 0 && weatherDayName(d.date) == 'today' ? 'Today' : DateFormat('EEE').format(d.date), style: dj(12, weight: 700, color: Colors.white)),
                            const SizedBox(height: 6),
                            Icon(skyIcon(d.shown), size: 22, fill: 1, color: d.shown == Sky.clear ? const Color(0xFFFFD166) : Colors.white),
                            const SizedBox(height: 6),
                            Text('${d.max}°', style: dj(14, weight: 800, color: Colors.white)),
                            Text('${d.min}°', style: dj(12, color: soft)),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Symbols.water_drop_rounded, size: 11, fill: 1, color: Color(0xFFA9DCFF)),
                                Text(' ${d.rain}%', style: dj(11.5, weight: 700, color: Colors.white)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text('Google Maps', style: dj(11, color: soft)),
        ],
      ),
    );
  }
}

/// The sky behind the numbers: drifting rain, a slow sun glow, or still when motion is off.
class _SkyBox extends StatefulWidget {
  const _SkyBox({required this.w, required this.padding, required this.child});
  final WeatherReport w;
  final EdgeInsets padding;
  final Widget child;
  @override
  State<_SkyBox> createState() => _SkyBoxState();
}

class _SkyBoxState extends State<_SkyBox> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    calm(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _colors(widget.w))),
      child: CustomPaint(
        painter: _SkyPainter(_c, widget.w.sky, widget.w.day),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    ),
  );
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.t, this.sky, this.day) : super(repaint: t);
  final Animation<double> t;
  final Sky sky;
  final bool day;

  @override
  void paint(Canvas c, Size s) {
    if (sky == Sky.rain || sky == Sky.storm) {
      final p = Paint()
        ..color = Colors.white.withValues(alpha: .16)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 26; i++) {
        // Whole laps per cycle, so the loop has no jump.
        final laps = 4 + i % 3, y = ((i * .37 + t.value * laps) % 1) * (s.height + 24) - 12;
        final x = ((i * .618) % 1) * (s.width + 20);
        c.drawLine(Offset(x, y), Offset(x - 3, y + 11), p);
      }
      return;
    }
    final r = s.width * (.34 + .03 * math.sin(t.value * 2 * math.pi)), o = Offset(s.width - 44, 40);
    final glow = sky == Sky.clear && day ? const Color(0xFFFFD166) : Colors.white;
    c.drawCircle(o, r, Paint()..shader = RadialGradient(colors: [glow.withValues(alpha: .3), glow.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: r)));
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.sky != sky || old.day != day;
}
