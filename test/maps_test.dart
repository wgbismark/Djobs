import 'package:flutter_test/flutter_test.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  test('decodes Google encoded polylines', () {
    final p = Geo.decode(r'_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(p, hasLength(3));
    expect(p[0].latitude, closeTo(38.5, 1e-5));
    expect(p[0].longitude, closeTo(-120.2, 1e-5));
    expect(p[2].latitude, closeTo(43.252, 1e-5));
    expect(p[2].longitude, closeTo(-126.453, 1e-5));
  });

  test('splits a route by distance and finds the point along it', () {
    final pts = [const LatLng(5.60, -0.20), const LatLng(5.60, -0.19), const LatLng(5.60, -0.10)];
    final mid = Geo.along(pts, .5);
    expect(mid.longitude, closeTo(-0.15, 1e-3));
    final (done, left) = Geo.split(pts, .5);
    expect(done.first, pts.first);
    expect(left.last, pts.last);
    expect(done.last, left.first);
    expect(Geo.along(pts, 0), pts.first);
    expect(Geo.along(pts, 1), pts.last);
  });

  test('demo areas land in the right part of Accra; no key means no map calls', () async {
    expect(Geo.meters(pinFor('House 14, Lagos Avenue, East Legon'), const LatLng(5.6355, -0.1610)), lessThan(1));
    expect(Geo.meters(pinFor('somewhere unknown'), accra), lessThan(5000));
    expect(mapsOn, isFalse); // tests build without MAPS_KEY
    expect(await Geo.search('Osu'), isEmpty);
    final r = await Geo.route(accra, pinFor('Madina'));
    expect(r.real, isFalse);
    expect(r.points.first, accra);
  });
}
