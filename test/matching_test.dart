import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/customer/state/job_store.dart';

/// A booking must reach the right artisans, or say why it didn't.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  http.Response ok(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json'});

  Future<DjobsApi> signedIn(Future<http.Response> Function(http.Request) h) async {
    final c = ApiClient(MemoryTokenStore(), client: MockClient(h));
    await c.saveTokens({'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900});
    return DjobsApi(c);
  }

  test('GPS off: no made-up place is sent, the artisan is told, and no demo jobs show', () async {
    final presence = <Map<String, dynamic>>[];
    final api = await signedIn((r) async {
      if (r.url.path.endsWith('/artisan/presence')) {
        presence.add(jsonDecode(r.body) as Map<String, dynamic>);
        return ok({'online': true, 'new_jobs': 0});
      }
      return ok({'online': true, 'data': []});
    });
    final w = WorkStore(api: api)..locateOnline = () async => throw 'Turn on location';
    w.setOnline(true);
    await Future<void>.delayed(const Duration(milliseconds: 2200)); // past the demo refill
    expect(presence.single.containsKey('location'), isFalse);
    expect(w.locationError, 'Turn on location');
    expect(w.feed, isEmpty);
    w.dispose();
  });

  test('a real request that fails to send shows why, with no demo estimates, and can be retried', () async {
    var refuse = true;
    final api = await signedIn((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/jobs')) {
        return refuse ? ok({'detail': 'Outside our area.'}, 422) : ok({'data': {'id': '1', 'ref': 'DJB-1', 'estimates_count': 0}}, 201);
      }
      return ok({'data': {}});
    });
    final s = JobStore(api: api);
    const home = Address(label: 'Home', line: 'House 1', area: 'Osu', lat: 5.55, lng: -.18);
    final j = s.submit(desc: 'Kitchen sink is leaking', urgency: 'Today', photos: 0, voice: 0, video: 0, address: home);
    await Future<void>.delayed(const Duration(milliseconds: 4800)); // past the first demo estimate
    expect(j.serverError, contains('Outside our area.'));
    expect(j.bids, isEmpty);
    refuse = false;
    await s.retrySend(home);
    expect(j.serverRef, 'DJB-1');
    expect(j.serverError, isNull);
    s.dispose();
  });

  test('an address nobody can place is not sent to a guessed spot', () async {
    var posted = false;
    final api = await signedIn((r) async {
      if (r.method == 'POST') posted = true;
      return ok({'data': {}});
    });
    final s = JobStore(api: api);
    final j = s.submit(desc: 'Kitchen sink is leaking', urgency: 'Today', photos: 0, voice: 0, video: 0, address: const Address(label: 'Home', line: 'Blue gate', area: 'Somewhere new'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(posted, isFalse);
    expect(j.serverError, contains('pin'));
    s.dispose();
  });
}
