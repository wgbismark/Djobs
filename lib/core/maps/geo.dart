import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as native;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

/// Google Maps Platform key, passed at build time:
///   flutter run --dart-define-from-file=config/secrets.json
/// Without it (tests, CI) every map falls back to the drawn placeholder.
const mapsKey = String.fromEnvironment('MAPS_KEY');

/// SHA-1 of the signing certificate (no colons). The key is locked to this app, so web
/// calls must say which app they come from.
const androidCert = String.fromEnvironment('ANDROID_CERT');
const appId = 'com.wgghana.djobs';

/// Tests can switch real maps off even when a key is compiled in.
bool mapsDisabled = false;
bool get mapsOn => mapsKey.isNotEmpty && !mapsDisabled;

const accra = LatLng(5.6037, -0.1870);

/// Rough centres of the Accra areas used in demo data, so demo jobs sit in the right place.
const _areas = <String, LatLng>{
  'east legon': LatLng(5.6355, -0.1610),
  'airport residential': LatLng(5.6050, -0.1750),
  'airport': LatLng(5.6050, -0.1750),
  'spintex': LatLng(5.6280, -0.1100),
  'adenta': LatLng(5.7070, -0.1560),
  'madina': LatLng(5.6830, -0.1650),
  'labone': LatLng(5.5640, -0.1730),
  'osu': LatLng(5.5560, -0.1820),
  'abossey okai': LatLng(5.5590, -0.2300),
  'cantonments': LatLng(5.5800, -0.1700),
  'tema': LatLng(5.6698, -0.0166),
  'kasoa': LatLng(5.5340, -0.4170),
  'dansoman': LatLng(5.5450, -0.2650),
  'achimota': LatLng(5.6200, -0.2300),
};

/// Best guess at where a free-text place is (demo data has names, not pins).
LatLng pinFor(String text) {
  final t = text.toLowerCase();
  for (final e in _areas.entries) {
    if (t.contains(e.key)) return e.value;
  }
  final h = t.hashCode;
  return LatLng(accra.latitude + ((h % 100) - 50) / 2500, accra.longitude + (((h ~/ 100) % 100) - 50) / 2500);
}

/// The centre of a known Accra area named in [text], or null. Never a guess.
LatLng? knownArea(String text) {
  final t = text.toLowerCase();
  for (final e in _areas.entries) {
    if (t.contains(e.key)) return e.value;
  }
  return null;
}

class PlaceHit {
  const PlaceHit(this.id, this.title, this.subtitle);
  final String id, title, subtitle;
}

/// A resolved spot: coordinates plus the two address lines the form needs.
class Spot {
  const Spot(this.at, this.line, this.area);
  final LatLng at;
  final String line, area;
}

class RouteInfo {
  const RouteInfo(this.points, this.meters, this.seconds, {this.real = true});
  final List<LatLng> points;
  final int meters, seconds;

  /// false when Google had no route and we drew a gentle curve instead.
  final bool real;

  String get km => (meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0);
  int get minutes => math.max(1, (seconds / 60).round());
}

/// Thin client for the Maps web services the app calls directly.
class Geo {
  Geo._();
  static http.Client client = http.Client();
  static const _t = Duration(seconds: 8);

  /// Key and app identity for every Maps Platform web call (also used by Weather).
  static Map<String, String> get headers => {
    'Content-Type': 'application/json',
    'X-Goog-Api-Key': mapsKey,
    if (defaultTargetPlatform == TargetPlatform.android) ...{'X-Android-Package': appId, 'X-Android-Cert': androidCert},
    if (defaultTargetPlatform == TargetPlatform.iOS) 'X-Ios-Bundle-Identifier': appId,
  };

  /// Places Autocomplete (New), biased to Ghana and to [near].
  static Future<List<PlaceHit>> search(String q, {LatLng? near, String? session}) async {
    if (!mapsOn || q.trim().length < 2) return const [];
    try {
      final r = await client
          .post(
            Uri.parse('https://places.googleapis.com/v1/places:autocomplete'),
            headers: headers,
            body: jsonEncode({
              'input': q.trim(),
              'includedRegionCodes': ['gh'],
              'languageCode': 'en',
              'sessionToken': ?session,
              'locationBias': {
                'circle': {
                  'center': {'latitude': (near ?? accra).latitude, 'longitude': (near ?? accra).longitude},
                  'radius': 30000.0,
                },
              },
            }),
          )
          .timeout(_t);
      if (r.statusCode != 200) return const [];
      final list = (jsonDecode(r.body)['suggestions'] as List?) ?? const [];
      return [
        for (final s in list)
          if (s['placePrediction'] case final Map p)
            PlaceHit(
              p['placeId'] as String,
              (p['structuredFormat']?['mainText']?['text'] ?? p['text']?['text'] ?? '') as String,
              (p['structuredFormat']?['secondaryText']?['text'] ?? '') as String,
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Place Details (New) for a search hit.
  static Future<Spot?> place(String id, {String? session}) async {
    if (!mapsOn) return null;
    try {
      final r = await client
          .get(
            Uri.parse('https://places.googleapis.com/v1/places/$id${session == null ? '' : '?sessionToken=$session'}'),
            headers: {...headers, 'X-Goog-FieldMask': 'location,displayName,formattedAddress,addressComponents'},
          )
          .timeout(_t);
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final loc = j['location'] as Map;
      final at = LatLng((loc['latitude'] as num).toDouble(), (loc['longitude'] as num).toDouble());
      final comps = [
        for (final c in (j['addressComponents'] as List? ?? const []))
          (types: List<String>.from((c['types'] as List?) ?? const []), name: (c['longText'] ?? c['shortText'] ?? '') as String),
      ];
      final name = (j['displayName']?['text'] ?? '') as String;
      final area = _area(comps);
      return Spot(at, name.isNotEmpty ? name : _line(comps, j['formattedAddress'] as String? ?? ''), area);
    } catch (_) {
      return null;
    }
  }

  /// Where a typed address is, for real jobs: the phone's geocoder, else a known
  /// area. Null when neither knows it: the caller must ask for the pin, not guess.
  static Future<LatLng?> find(String address) async {
    try {
      final hits = await native.Geocoding().locationFromAddress('$address, Ghana').timeout(_t);
      for (final h in hits) {
        if (h.latitude > 4.5 && h.latitude < 11.5 && h.longitude > -3.5 && h.longitude < 1.5) return LatLng(h.latitude, h.longitude);
      }
    } catch (_) {}
    return knownArea(address);
  }

  /// Reverse geocode: what's at this pin? Uses the phone's own geocoder (free, no key);
  /// Google's Geocoding web service only as a fallback.
  static Future<Spot?> reverse(LatLng p) async {
    try {
      final marks = await native.Geocoding().placemarkFromCoordinates(p.latitude, p.longitude).timeout(_t);
      if (marks.isNotEmpty) {
        final m = marks.first;
        bool real(String? s) => s != null && s.trim().isNotEmpty && s != 'Unnamed Road' && !RegExp(r'^[A-Z0-9]{4}[+][A-Z0-9]{2,3}').hasMatch(s);
        final road = [if (real(m.subThoroughfare)) m.subThoroughfare!, if (real(m.thoroughfare)) m.thoroughfare!].join(' ');
        final line = road.isNotEmpty ? road : (real(m.name) ? m.name! : (real(m.street) ? m.street! : ''));
        final hood = real(m.subLocality) ? m.subLocality! : '';
        final city = real(m.locality) ? m.locality! : (real(m.subAdministrativeArea) ? m.subAdministrativeArea! : '');
        final area = [if (hood.isNotEmpty) hood, if (city.isNotEmpty && city != hood) city].join(', ');
        if (line.isNotEmpty || area.isNotEmpty) return Spot(p, line, area);
      }
    } catch (_) {}
    if (!mapsOn) return null;
    try {
      final r = await client
          .get(Uri.parse('https://maps.googleapis.com/maps/api/geocode/json?latlng=${p.latitude},${p.longitude}&language=en&key=$mapsKey'))
          .timeout(_t);
      if (r.statusCode != 200) return null;
      final results = (jsonDecode(r.body)['results'] as List?) ?? const [];
      final good = results.where((e) => !((e['types'] as List?) ?? const []).contains('plus_code')).toList();
      if (good.isEmpty) return null;
      final best = good.first;
      final comps = [
        for (final c in (best['address_components'] as List))
          (types: List<String>.from((c['types'] as List?) ?? const []), name: c['long_name'] as String),
      ];
      return Spot(p, _line(comps, best['formatted_address'] as String), _area(comps));
    } catch (_) {
      return null;
    }
  }

  /// Routes API driving route (traffic aware). Falls back to a drawn curve.
  static Future<RouteInfo> route(LatLng a, LatLng b) async {
    if (mapsOn) {
      try {
        final r = await client
            .post(
              Uri.parse('https://routes.googleapis.com/directions/v2:computeRoutes'),
              headers: {...headers, 'X-Goog-FieldMask': 'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline'},
              body: jsonEncode({
                'origin': _wp(a),
                'destination': _wp(b),
                'travelMode': 'DRIVE',
                'routingPreference': 'TRAFFIC_AWARE',
              }),
            )
            .timeout(_t);
        if (r.statusCode == 200) {
          final routes = (jsonDecode(r.body)['routes'] as List?) ?? const [];
          if (routes.isNotEmpty) {
            final rt = routes.first;
            final pts = decode(rt['polyline']['encodedPolyline'] as String);
            final secs = int.tryParse('${rt['duration']}'.replaceAll('s', '')) ?? 0;
            if (pts.length > 1) return RouteInfo(pts, (rt['distanceMeters'] as num?)?.toInt() ?? meters(a, b).round(), secs);
          }
        }
      } catch (_) {}
    }
    final d = meters(a, b);
    return RouteInfo(curve(a, b), (d * 1.3).round(), (d * 1.3 / 6.5).round(), real: false);
  }

  static Map<String, Object> _wp(LatLng p) => {
    'location': {
      'latLng': {'latitude': p.latitude, 'longitude': p.longitude},
    },
  };

  static String _pick(List<({List<String> types, String name})> c, List<String> want) {
    for (final w in want) {
      for (final x in c) {
        if (x.types.contains(w) && x.name.isNotEmpty) return x.name;
      }
    }
    return '';
  }

  static String _line(List<({List<String> types, String name})> c, String formatted) {
    final no = _pick(c, ['street_number']);
    final road = _pick(c, ['route']);
    final named = _pick(c, ['premise', 'establishment', 'point_of_interest']);
    if (road.isNotEmpty && road != 'Unnamed Road') return [if (no.isNotEmpty) no, road].join(' ');
    if (named.isNotEmpty) return named;
    return formatted.split(',').first.trim();
  }

  static String _area(List<({List<String> types, String name})> c) {
    final hood = _pick(c, ['neighborhood', 'sublocality_level_1', 'sublocality', 'administrative_area_level_3']);
    final city = _pick(c, ['locality', 'administrative_area_level_2']);
    return [if (hood.isNotEmpty) hood, if (city.isNotEmpty && city != hood) city].join(', ');
  }

  /// Google encoded polyline → points.
  static List<LatLng> decode(String s) {
    final out = <LatLng>[];
    var i = 0, lat = 0, lng = 0;
    while (i < s.length) {
      for (var k = 0; k < 2; k++) {
        var shift = 0, result = 0, b = 0;
        do {
          b = s.codeUnitAt(i++) - 63;
          result |= (b & 0x1f) << shift;
          shift += 5;
        } while (b >= 0x20);
        final d = (result & 1) != 0 ? ~(result >> 1) : result >> 1;
        if (k == 0) {
          lat += d;
        } else {
          lng += d;
        }
      }
      out.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return out;
  }

  /// A soft arc between two points, for when there is no real route.
  static List<LatLng> curve(LatLng a, LatLng b, {int n = 40}) {
    final mx = (a.latitude + b.latitude) / 2 - (b.longitude - a.longitude) * .18;
    final my = (a.longitude + b.longitude) / 2 + (b.latitude - a.latitude) * .18;
    return [
      for (var i = 0; i <= n; i++)
        () {
          final t = i / n, u = 1 - t;
          return LatLng(u * u * a.latitude + 2 * u * t * mx + t * t * b.latitude, u * u * a.longitude + 2 * u * t * my + t * t * b.longitude);
        }(),
    ];
  }

  static double meters(LatLng a, LatLng b) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude), dLng = rad(b.longitude - a.longitude);
    final h = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  /// The point [t] (0–1) of the way along [pts], measured by distance.
  static LatLng along(List<LatLng> pts, double t) {
    if (pts.length < 2) return pts.first;
    final seg = <double>[];
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final d = meters(pts[i - 1], pts[i]);
      seg.add(d);
      total += d;
    }
    var want = total * t.clamp(0.0, 1.0);
    for (var i = 0; i < seg.length; i++) {
      if (want <= seg[i] || i == seg.length - 1) {
        final f = seg[i] == 0 ? 0.0 : (want / seg[i]).clamp(0.0, 1.0);
        final p = pts[i], q = pts[i + 1];
        return LatLng(p.latitude + (q.latitude - p.latitude) * f, p.longitude + (q.longitude - p.longitude) * f);
      }
      want -= seg[i];
    }
    return pts.last;
  }

  /// Splits the route at [t] (0–1, by distance): the part travelled and the part left.
  static (List<LatLng>, List<LatLng>) split(List<LatLng> pts, double t) {
    if (pts.length < 2) return (pts, pts);
    var total = 0.0;
    final cum = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      total += meters(pts[i - 1], pts[i]);
      cum.add(total);
    }
    final want = total * t.clamp(0.0, 1.0);
    var i = 1;
    while (i < pts.length - 1 && cum[i] < want) {
      i++;
    }
    final mid = along(pts, t);
    return ([...pts.sublist(0, i), mid], [mid, ...pts.sublist(i)]);
  }

  static LatLngBounds bounds(Iterable<LatLng> pts) {
    var s = 90.0, w = 180.0, n = -90.0, e = -180.0;
    for (final p in pts) {
      s = math.min(s, p.latitude);
      n = math.max(n, p.latitude);
      w = math.min(w, p.longitude);
      e = math.max(e, p.longitude);
    }
    return LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e));
  }
}
