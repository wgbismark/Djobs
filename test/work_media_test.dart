import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/customer/screens/request/attachments.dart' show DraftMedia;
import 'package:djobs/customer/state/job_store.dart';

http.Response _json(Object b, [int s = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json'});

DjobsApi _api(FutureOr<http.Response> Function(http.Request r) answer) =>
    DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => answer(r))));

const _limit = 'Up to 5 photos and one video of the finished work.';
const _expired = 'Some photos or videos were not found. Add them again.';
const _voice = 'Add photos or a video of the finished work, not voice notes.';

http.Response _refused(String m) => _json({
  'title': 'Unprocessable',
  'detail': 'The given data was invalid.',
  'errors': {
    'media': [m],
  },
}, 422);

Map<String, dynamic> _m(String id, String kind, String? stage) => {
  'id': id,
  'kind': kind,
  'duration_seconds': kind == 'video' ? 20 : null,
  'url': 'https://files.test/$id.jpg',
  'stage': ?stage,
};

final _dir = Directory.systemTemp.createTempSync('djobs_work');
DraftMedia _photo(String name) {
  final f = File('${_dir.path}/$name.jpg')..writeAsBytesSync([1, 2, 3]);
  return DraftMedia(kind: 'photo', path: f.path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('rules', () {
    test('each picture is shown under its stage; old items without a stage are "Before"', () {
      expect(stageOf(_m('a', 'photo', 'request')), MediaStage.before);
      expect(stageOf(_m('b', 'photo', null)), MediaStage.before);
      expect(stageOf(_m('c', 'photo', 'work_done')), MediaStage.workDone);
      expect(stageOf(_m('d', 'video', 'customer_after')), MediaStage.after);
      final all = [_m('a', 'photo', 'request'), _m('c', 'photo', 'work_done'), _m('d', 'video', 'customer_after')];
      expect(mediaOf(all, MediaStage.workDone).single['id'], 'c');
    });

    test('room left: 5 photos and 1 video per person, never below zero', () {
      expect(workRoom(const []), (photos: 5, videos: 1));
      expect(workRoom([for (var i = 0; i < 3; i++) _m('p$i', 'photo', 'work_done')]), (photos: 2, videos: 1));
      expect(workRoom([for (var i = 0; i < 7; i++) _m('p$i', 'photo', 'work_done'), _m('v', 'video', 'work_done')]), (photos: 0, videos: 0));
    });

    test('the server’s message about the pictures is used as it is', () {
      const e = ApiException(422, 'The given data was invalid.', fields: {
        'media': [_limit],
      });
      expect(mediaProblem(e), _limit);
      const nested = ApiException(422, 'x', fields: {
        'media.0': [_expired],
      });
      expect(mediaProblem(nested), _expired);
      expect(mediaMissing(_expired), isTrue);
      expect(mediaMissing(_limit), isFalse);
      expect(mediaProblem(const ApiException(409, 'Too late')), isNull);
    });

    test('a poll with the same pictures keeps the links (no flicker); new pictures or old links are replaced', () {
      final shown = [_m('a', 'photo', 'request')];
      expect(freshMedia(shown, DateTime.now(), [_m('a', 'photo', 'request')]), isNull);
      expect(freshMedia(shown, DateTime.now(), [_m('a', 'photo', 'request'), _m('b', 'photo', 'work_done')])!.length, 2);
      expect(freshMedia(shown, DateTime.now().subtract(const Duration(minutes: 26)), [_m('a', 'photo', 'request')]), isNotNull);
      expect(freshMedia(shown, DateTime.now(), null), isNull);
    });

    test('upload: what was sent keeps its id, a retry sends only the rest, stop is honoured', () async {
      final a = _photo('u1'), b = _photo('u2'), c = _photo('u3');
      var calls = 0;
      Future<String> flaky(DraftMedia m) async {
        calls++;
        if (m == b && calls == 2) throw const ApiException(0, 'offline');
        return 'id-${m.name}';
      }

      await expectLater(uploadWorkMedia([a, b, c], send: flaky), throwsA(isA<ApiException>()));
      expect(a.uploadedId, 'id-u1.jpg');
      expect(b.uploadedId, isNull);
      final ids = await uploadWorkMedia([a, b, c], send: flaky);
      expect(ids, ['id-u1.jpg', 'id-u2.jpg', 'id-u3.jpg']);
      expect(calls, 4, reason: 'u1 is never sent twice');

      final d = _photo('u4');
      await expectLater(uploadWorkMedia([d], send: flaky, stop: () => true), throwsA(isA<UploadStopped>()));
      expect(uploadProblem(const ApiException(0, '')), contains('No connection'));
      expect(uploadProblem(_photoTooBig), _photoTooBig.fields['file']!.first);
    });
  });

  group('API', () {
    test('complete: no body without pictures, {media} with them; confirm and after-media carry the ids', () async {
      final seen = <String, String>{};
      final api = _api((r) {
        seen['${r.method} ${r.url.path}${seen.containsKey('${r.method} ${r.url.path}') ? '#2' : ''}'] = r.body;
        return _json({'data': {'status': 'completed'}});
      });
      await api.completeJob('j1');
      await api.completeJob('j1', media: ['m1', 'm2']);
      await api.confirmJob('j1', 5, media: ['m3']);
      await api.confirmJob('j2', 4);
      await api.addAfterMedia('j1', ['m4']);
      expect(seen['POST /v1/jobs/j1/complete'] ?? seen.entries.firstWhere((e) => e.key.endsWith('/jobs/j1/complete')).value, isEmpty);
      final second = seen.entries.firstWhere((e) => e.key.endsWith('/jobs/j1/complete#2')).value;
      expect(jsonDecode(second), {'media': ['m1', 'm2']});
      final confirm = jsonDecode(seen.entries.firstWhere((e) => e.key.endsWith('/jobs/j1/confirm')).value) as Map;
      expect(confirm['media'], ['m3']);
      expect(confirm['rating'], 5);
      final plain = jsonDecode(seen.entries.firstWhere((e) => e.key.endsWith('/jobs/j2/confirm')).value) as Map;
      expect(plain.containsKey('media'), isFalse);
      expect(jsonDecode(seen.entries.firstWhere((e) => e.key.endsWith('/after-media')).value), {'media': ['m4']});
    });
  });

  group('artisan: mark complete', () {
    ArtJob job() => ArtJob(id: 'DJB-1', customer: 'Ama Owusu', area: 'Osu', address: 'Osu', km: 1, category: 'plumbing', desc: 'Leak', urgency: 'Today')
      ..serverId = 'j1'
      ..serverRef = 'DJB-1'
      ..status = ArtStatus.inProgress;

    test('sends the ids, and shows the artisan’s new pictures from the server', () async {
      String? body;
      final w = WorkStore(
        api: _api((r) {
          if (r.url.path.endsWith('/complete')) {
            body = r.body;
            return _json({'data': {'status': 'completed'}});
          }
          return _json({
            'data': {
              'status': 'completed',
              'media': [_m('m1', 'photo', 'work_done')],
            },
          });
        }),
      )..job = job();
      expect(await w.complete(media: ['m1']), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(jsonDecode(body!), {'media': ['m1']});
      expect(w.job!.status, ArtStatus.completed);
      expect(mediaOf(w.job!.media, MediaStage.workDone).single['id'], 'm1');
    });

    test('a refused picture list comes back exactly as the server says it', () async {
      for (final m in [_limit, _voice, _expired]) {
        final w = WorkStore(api: _api((r) => r.url.path.endsWith('/complete') ? _refused(m) : _json({'data': {'status': 'in_progress'}})))..job = job();
        expect(await w.complete(media: ['m1']), m);
        expect(w.job!.status, ArtStatus.inProgress);
      }
    });
  });

  group('customer', () {
    Job booked() => Job(id: 'L1', category: 'plumbing', desc: 'Leak', urgency: 'Today', postedAt: DateTime(2026, 12, 1), status: JobStatus.completed)
      ..serverId = 'j1'
      ..artisanId = 'live:a';

    test('after-media: sent, then the job’s pictures refresh; 409 after confirming is shown as it is', () async {
      var confirmed = false;
      final s = JobStore(
        api: _api((r) {
          if (r.url.path.endsWith('/after-media')) {
            return confirmed
                ? _json({'title': 'Conflict', 'detail': 'You can add photos of the finished work until you confirm the job.'}, 409)
                : _json({'data': {'status': 'completed'}});
          }
          return _json({
            'data': {
              'status': 'completed',
              'media': [_m('w1', 'photo', 'work_done'), _m('c1', 'photo', 'customer_after')],
            },
          });
        }),
      )..job = booked();
      expect(await s.addAfterMedia(['c1']), isNull);
      expect(mediaOf(s.job!.media, MediaStage.after).single['id'], 'c1');
      confirmed = true;
      expect(await s.addAfterMedia(['c2']), 'You can add photos of the finished work until you confirm the job.');
    });

    test('confirm with photos: ids are sent; a refused list is shown as it is and the job stays open', () async {
      Map? sent;
      var refuse = true;
      final s = JobStore(
        api: _api((r) {
          sent = jsonDecode(r.body) as Map;
          return refuse ? _refused(_limit) : _json({'data': {'status': 'rated'}});
        }),
      )..job = booked();
      expect(await s.confirmAndRate(5, media: ['c1']), _limit);
      expect(s.job!.status, JobStatus.completed);
      refuse = false;
      expect(await s.confirmAndRate(5, media: ['c1']), isNull);
      expect(sent!['media'], ['c1']);
      expect(s.job!.status, JobStatus.rated);
    });

    test('a complaint open on the job is noticed (status disputed)', () async {
      final s = JobStore(api: _api((r) => _json({'data': {'status': 'disputed', 'media': []}})))..job = booked();
      await s.refreshMedia();
      expect(s.job!.disputed, isTrue);
    });
  });

  group('the "add pictures" screen', () {
    Future<Object? Function()> pushIt(WidgetTester t, Widget screen, {Size size = const Size(390, 844), bool dark = false}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Object? result = 'not closed';
      await t.pumpWidget(
        MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => result = await Navigator.of(c).push<Object?>(MaterialPageRoute(builder: (_) => screen)),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      return () => result;
    }


    Future<void> go(WidgetTester t) async {
      await t.pump();
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> tapText(WidgetTester t, String s) async {
      await t.ensureVisible(find.text(s));
      await t.tap(find.text(s));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
    }

    WorkMediaScreen screen(
      String key, {
      required Future<String?> Function(List<String>) submit,
      Future<String> Function(DraftMedia)? send,
      bool optional = true,
      List<Map<String, dynamic>> sent = const [],
    }) => WorkMediaScreen(
      draftKey: key,
      title: 'Finish the job',
      lead: 'Add photos of the work done, if you like.',
      optional: optional,
      sent: sent,
      action: (n) => n == 0 ? 'Mark complete' : 'Mark complete with $n pictures',
      skipLabel: 'Mark complete without pictures',
      send: send,
      submit: submit,
    );

    testWidgets('no pictures: "Mark complete" always works and closes the screen', (t) async {
      List<String>? got;
      final result = await pushIt(t, screen('k0', submit: (ids) async {
        got = ids;
        return null;
      }, send: (_) async => 'x'));
      await go(t);
      expect(find.text('Finish the job'), findsOneWidget);
      await tapText(t, 'Mark complete');
      expect(got, isEmpty);
      expect(result(), true);
    });

    testWidgets('upload fails: pictures are kept, the reason is shown, "Try again" sends only what is left', (t) async {
      WorkDrafts.keep('k1', [_photo('a'), _photo('b')]);
      var offline = true;
      final sends = <String>[];
      List<String>? got;
      final result = await pushIt(t, screen('k1', submit: (ids) async {
        got = ids;
        return null;
      }, send: (m) async {
        sends.add(m.name);
        if (m.name == 'b.jpg' && offline) throw const ApiException(0, 'offline');
        return 'id-${m.name}';
      }));
      await go(t);
      await tapText(t, 'Mark complete with 2 pictures');
      expect(find.textContaining('No connection. Your pictures are kept here'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Mark complete without pictures'), findsOneWidget);
      expect(got, isNull, reason: 'nothing was marked complete');
      expect(WorkDrafts.of('k1').length, 2, reason: 'the picks survive leaving the screen');
      offline = false;
      await tapText(t, 'Try again');
      expect(sends, ['a.jpg', 'b.jpg', 'b.jpg']);
      expect(got, ['id-a.jpg', 'id-b.jpg']);
      expect(result(), true);
      expect(WorkDrafts.of('k1'), isEmpty);
    });

    testWidgets('the server refuses the list: its message is shown as it is; expired uploads are sent again', (t) async {
      WorkDrafts.keep('k2', [_photo('c')]);
      final answers = [_limit, _expired, null];
      final sends = <String>[];
      await pushIt(t, screen('k2', submit: (ids) async => answers.removeAt(0), send: (m) async {
        sends.add(m.name);
        return 'id${sends.length}';
      }));
      await go(t);
      await tapText(t, 'Mark complete with 1 pictures');
      expect(find.text(_limit), findsOneWidget);
      await tapText(t, 'Try again');
      expect(find.text(_expired), findsOneWidget);
      expect(sends.length, 1, reason: 'the limit error did not need a new upload');
      await tapText(t, 'Try again');
      expect(sends.length, 2, reason: 'expired on the server, so it was uploaded again');
    });

    testWidgets('"Mark complete without pictures" after a failure', (t) async {
      WorkDrafts.keep('k3', [_photo('d')]);
      List<String>? got;
      final result = await pushIt(t, screen('k3', submit: (ids) async {
        got = ids;
        return null;
      }, send: (_) async => throw const ApiException(500, 'Server trouble')));
      await go(t);
      await tapText(t, 'Mark complete with 1 pictures');
      expect(find.text('Server trouble'), findsOneWidget);
      await tapText(t, 'Mark complete without pictures');
      expect(got, isEmpty);
      expect(result(), true);
    });

    testWidgets('Stop: the upload stops after the current picture, nothing is lost, back works again', (t) async {
      WorkDrafts.keep('k4', [_photo('e'), _photo('f')]);
      final gate = Completer<String>();
      final result = await pushIt(t, screen('k4', submit: (_) async => null, send: (m) => m.name == 'e.jpg' ? gate.future : Future.value('x')));
      await go(t);
      await t.tap(find.text('Mark complete with 2 pictures'));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Sending pictures: 1 of 2'), findsOneWidget);

      await t.tap(find.text('Stop'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Stopping after this picture…'), findsOneWidget);
      gate.complete('id-e');
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('Stopped. Nothing was lost'), findsOneWidget);
      expect(WorkDrafts.of('k4').first.uploadedId, 'id-e');
      await t.binding.handlePopRoute(); // the phone’s back button
      await t.pump(const Duration(seconds: 1));
      expect(result(), isNull, reason: 'backed out: nothing was marked complete');
      expect(WorkDrafts.of('k4').length, 2);
    });

    testWidgets('a picture deleted from the phone is taken out, with a word why', (t) async {
      WorkDrafts.keep('k5', [DraftMedia(kind: 'photo', path: '${_dir.path}/gone.jpg'), _photo('g')]);
      var submitted = false;
      await pushIt(t, screen('k5', submit: (_) async {
        submitted = true;
        return null;
      }, send: (_) async => 'x'));
      await go(t);
      await tapText(t, 'Mark complete with 2 pictures');
      expect(find.textContaining('no longer on this phone'), findsOneWidget);
      expect(find.text('Mark complete with 1 pictures'), findsOneWidget);
      expect(submitted, isFalse);
    });

    testWidgets('customer: the button waits for a picture; when 5 photos and a video are already sent, it says so', (t) async {
      await pushIt(t, screen('k6', optional: false, submit: (_) async => null, send: (_) async => 'x', sent: [
        for (var i = 0; i < 5; i++) _m('p$i', 'photo', 'customer_after'),
        _m('v', 'video', 'customer_after'),
      ]));
      await go(t);
      expect(find.textContaining('You’ve added the most pictures for this job'), findsOneWidget);
      expect(find.textContaining('These stay with the job.'), findsOneWidget);
      await t.tap(find.text('Mark complete'));
      await t.pump();
      expect(find.text('Finish the job'), findsOneWidget, reason: 'nothing to send, so it stays');
    });

    for (final (size, dark) in [(const Size(320, 568), false), (const Size(390, 844), true), (const Size(1024, 768), false)]) {
      testWidgets('fits a ${size.width.toInt()}×${size.height.toInt()} screen${dark ? ' (dark)' : ''} with picks and an error', (t) async {
        WorkDrafts.keep('r${size.width}', [for (final n in ['r1', 'r2', 'r3', 'r4', 'r5']) _photo(n), DraftMedia(kind: 'video', path: _photo('rv').path, seconds: 42)]);
        await pushIt(t, screen('r${size.width}', submit: (_) async => _limit, send: (_) async => 'x', sent: [_m('s1', 'photo', 'work_done')]), size: size, dark: dark);
        await go(t);
        await tapText(t, 'Mark complete with 6 pictures');
        expect(find.text(_limit), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  testWidgets('the job’s pictures are grouped: Before, Work done, After', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StagedJobMedia(
            media: [_m('a', 'photo', 'request'), _m('b', 'photo', 'work_done'), _m('c', 'video', 'work_done'), _m('d', 'photo', 'customer_after')],
            who: const {MediaStage.workDone: 'by Kofi', MediaStage.after: 'by you'},
          ),
        ),
      ),
    );
    expect(find.text('BEFORE'), findsOneWidget);
    expect(find.text('WORK DONE'), findsOneWidget);
    expect(find.text('AFTER'), findsOneWidget);
    expect(find.text('by Kofi · 1 photo, 1 video'), findsOneWidget);
    expect(find.text('by you · 1 photo'), findsOneWidget);
  });

  group('report a problem on a real job', () {
    Widget app(DjobsApi api, CaseStore cases, {bool photos = true}) => MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: api),
        ChangeNotifierProvider<CaseStore>.value(value: cases),
      ],
      child: MaterialApp(
        home: ReportScreen(side: CaseSide.customer, jobId: 'L1', serverJobId: 'j1', canAddPhotos: photos),
      ),
    );

    Future<void> fill(WidgetTester t) async {
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('The work isn’t right'));
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(find.byType(TextField), 'The tap still leaks after the repair.');
      await t.pump();
    }

    testWidgets('opens the real case, then sends the photos with after-media', (t) async {
      WorkDrafts.keep('after:j1', [_photo('rp')]);
      final calls = <String>[];
      final cases = CaseStore();
      final api = _api((r) {
        calls.add('${r.method} ${r.url.path.replaceFirst('/v1', '')}');
        if (r.url.path.endsWith('/jobs/j1/cases')) {
          return _json({'data': {'id': 'c1', 'ref': 'CS-00007', 'type': 'quality', 'status': 'open'}}, 201);
        }
        if (r.url.path.endsWith('/jobs/media')) return _json({'media': {'id': 'm9'}}, 201);
        if (r.url.path.endsWith('/after-media')) return _json({'data': {'status': 'disputed'}});
        return _json({'data': {'id': 'c1', 'ref': 'CS-00007', 'status': 'open', 'messages': []}});
      });
      await t.pumpWidget(app(api, cases));
      await fill(t);
      expect(find.text('Add photos (optional)'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('Send to D-JOBS'));
        for (var i = 0; i < 20 && !calls.any((c) => c.contains('after-media')); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await t.pump(const Duration(seconds: 1));
      expect(calls.where((c) => c.startsWith('POST')).toList(), ['POST /jobs/j1/cases', 'POST /jobs/media', 'POST /jobs/j1/after-media']);
      expect(cases.openFor(CaseSide.customer, 'L1')!.serverId, 'c1');
      expect(WorkDrafts.of('after:j1'), isEmpty);
    });

    testWidgets('409 (a case is already open, or the 7 days have passed) is shown as it is', (t) async {
      const why = 'This job already has an open case.';
      final api = _api((r) => _json({'title': 'Conflict', 'detail': why}, 409));
      await t.pumpWidget(app(api, CaseStore(), photos: false));
      await fill(t);
      expect(find.text('Add photos (optional)'), findsNothing);
      await t.tap(find.text('Send to D-JOBS'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text(why), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}

const _photoTooBig = ApiException(422, 'invalid', fields: {
  'file': ['The file may not be greater than 5120 kilobytes.'],
});
