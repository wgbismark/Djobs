import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/customer/screens/request/attachments.dart';
import 'package:djobs/customer/state/job_store.dart';

http.Response ok(Object b, [int s = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const home = Address(label: 'Home', line: 'House 1', area: 'Osu', lat: 5.55, lng: -.18);

  test('photos, video and voice note upload first and go out with the request; edit resends without re-uploading; cancel calls once', () async {
    final dir = Directory.systemTemp.createTempSync('djobs_media');
    File('${dir.path}/a.jpg').writeAsBytesSync([1, 2, 3]);
    File('${dir.path}/v.mp4').writeAsBytesSync([4, 5]);
    File('${dir.path}/n.m4a').writeAsBytesSync([6]);
    final uploads = <String>[], posts = <Map>[], cancels = <String>[];
    var n = 0;
    final c = ApiClient(MemoryTokenStore(), client: MockClient((r) async {
      if (r.url.path.endsWith('/jobs/media')) {
        uploads.add(r.headers['content-type'] ?? '');
        return ok({'media': {'id': 'm${uploads.length}', 'kind': 'photo'}}, 201);
      }
      if (r.method == 'POST' && r.url.path.endsWith('/jobs')) {
        posts.add(jsonDecode(r.body) as Map);
        n++;
        return ok({'data': {'id': 'j$n', 'ref': 'DJB-$n', 'estimates_count': 0, 'status': 'open'}}, 201);
      }
      if (r.url.path.endsWith('/cancel')) {
        cancels.add(r.url.path);
        return ok({'data': {'status': 'cancelled', 'refunds': []}});
      }
      return ok({'data': []});
    }));
    await c.saveTokens({'access_token': 'a', 'refresh_token': 'r'});
    final s = JobStore(api: DjobsApi(c));
    final media = [
      DraftMedia(kind: 'photo', path: '${dir.path}/a.jpg'),
      DraftMedia(kind: 'video', path: '${dir.path}/v.mp4', seconds: 20),
      DraftMedia(kind: 'voice', path: '${dir.path}/n.m4a', seconds: 35),
    ];
    s.submit(desc: 'Tap is leaking badly', urgency: 'Today', photos: 1, voice: 35, video: 20, address: home, media: media);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(uploads, hasLength(3));
    expect(posts.single['media'], ['m1', 'm2', 'm3']);
    expect(s.job!.serverRef, 'DJB-1');
    expect(s.job!.bids, isEmpty); // no demo estimates on a real request

    // Edit: the old request is withdrawn, the new one goes out, nothing is uploaded again.
    expect(await s.editAndResend(desc: 'Tap and pipe are leaking', urgency: 'This week', media: media, address: home), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(cancels, ['/v1/jobs/j1/cancel']);
    expect(uploads, hasLength(3));
    expect(posts.last['description'], 'Tap and pipe are leaking');
    expect(posts.last['media'], ['m1', 'm2', 'm3']);
    expect(s.job!.serverRef, 'DJB-2');

    // Cancel: once, and the request is withdrawn.
    expect(await s.cancelBooking(reason: 'I fixed it myself'), isNull);
    expect(cancels, ['/v1/jobs/j1/cancel', '/v1/jobs/j2/cancel']);
    expect(s.job!.status, JobStatus.cancelled);
    s.dispose();
    dir.deleteSync(recursive: true);
  });

  test('a refused cancel shows the server’s reason', () async {
    final c = ApiClient(MemoryTokenStore(), client: MockClient((r) async => ok({'detail': 'The artisan is already at your gate.'}, 409)));
    await c.saveTokens({'access_token': 'a', 'refresh_token': 'r'});
    final s = JobStore(api: DjobsApi(c));
    s.job = Job(id: 'DJB-5', category: 'plumbing', desc: 'x', urgency: 'Today', postedAt: DateTime.now())
      ..serverId = 'j5'
      ..status = JobStatus.arrived;
    expect(await s.cancelBooking(), 'The artisan is already at your gate.');
    expect(s.job!.status, JobStatus.arrived);
    s.dispose();
  });
}
