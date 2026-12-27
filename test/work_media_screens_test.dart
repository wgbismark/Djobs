import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/jobs/jobs_screen.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/customer/screens/request/attachments.dart' show DraftMedia;
import 'package:djobs/customer/screens/review/review_screen.dart';
import 'package:djobs/customer/screens/tracking/tracking_screen.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';

http.Response _json(Object b, [int s = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json'});

Map<String, dynamic> _m(String id, String kind, String stage) => {
  'id': id,
  'kind': kind,
  'duration_seconds': kind == 'video' ? 20 : null,
  'url': 'https://files.test/$id.jpg',
  'stage': stage,
};

void _size(WidgetTester t, [Size s = const Size(390, 1600)]) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('artisan job card', () {
    late List<String> calls;
    late String? completeBody;

    (WorkStore, DjobsApi) store({List<Map<String, dynamic>> media = const []}) {
      calls = [];
      completeBody = null;
      final api = DjobsApi(
        ApiClient(
          MemoryTokenStore(),
          client: MockClient((r) async {
            calls.add('${r.method} ${r.url.path.replaceFirst('/v1', '')}');
            if (r.url.path.endsWith('/complete')) {
              completeBody = r.body;
              return _json({'data': {'status': 'completed'}});
            }
            if (r.url.path.endsWith('/cases')) return _json({'data': []});
            return _json({'data': {'status': calls.any((c) => c.endsWith('/complete')) ? 'completed' : 'in_progress', 'media': media}});
          }),
        ),
      );
      final w = WorkStore(api: api)
        ..job = (ArtJob(id: 'DJB-7', customer: 'Ama Owusu', area: 'Osu', address: 'House 4, Osu', km: 1, category: 'plumbing', desc: 'Leak', urgency: 'Today')
          ..serverId = 'j7'
          ..serverRef = 'DJB-7'
          ..estimate = 300
          ..finalFee = 300
          ..media = [...media]
          ..mediaAt = DateTime.now()
          ..status = ArtStatus.inProgress);
      return (w, api);
    }

    Widget app(WorkStore w, DjobsApi api) => MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: api),
        ChangeNotifierProvider<WorkStore>.value(value: w),
        ChangeNotifierProvider<CaseStore>(create: (_) => CaseStore()),
      ],
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ActiveJobCard(job: w.job!)))),
    );

    testWidgets('"Complete job" opens "Finish the job"; backing out sends nothing; "Mark complete" without pictures sends no body', (t) async {
      _size(t);
      final (w, api) = store(media: [_m('b1', 'photo', 'request')]);
      await t.pumpWidget(app(w, api));
      await _settle(t);
      expect(find.text('BEFORE'), findsOneWidget, reason: 'the customer’s booking photos');
      await t.tap(find.text('Complete job'));
      await _settle(t);
      expect(find.text('Finish the job'), findsOneWidget);
      expect(find.text('Photo'), findsOneWidget);
      expect(find.text('Video'), findsOneWidget);
      await t.binding.handlePopRoute(); // changed their mind
      await _settle(t);
      expect(calls.where((c) => c.endsWith('/complete')), isEmpty);
      expect(w.job!.status, ArtStatus.inProgress);

      await t.tap(find.text('Complete job'));
      await _settle(t);
      await t.tap(find.text('Mark complete'));
      await _settle(t);
      expect(completeBody, isEmpty);
      expect(w.job!.status, ArtStatus.completed);
      expect(find.text('Finish the job'), findsNothing);
      expect(find.textContaining('will check the work and confirm'), findsOneWidget);
    });

    testWidgets('after an undo, the pictures already sent are shown and only the room left can be added', (t) async {
      _size(t);
      final (w, api) = store(media: [
        for (var i = 0; i < 3; i++) _m('w$i', 'photo', 'work_done'),
        _m('wv', 'video', 'work_done'),
      ]);
      await t.pumpWidget(app(w, api));
      await _settle(t);
      expect(find.text('WORK DONE'), findsOneWidget);
      expect(find.text('by you · 3 photos, 1 video'), findsOneWidget);
      await t.tap(find.text('Complete job'));
      await _settle(t);
      expect(find.text('Already sent with this job'), findsOneWidget);
      expect(find.text('These stay with the job. You can add 2 more photos.'), findsOneWidget);
      expect(find.text('Video'), findsNothing, reason: 'the one video is already sent');
      expect(find.text('0/2'), findsOneWidget);
    });
  });

  group('customer', () {
    late List<String> calls;
    late Map<String, dynamic>? confirmBody;

    JobStore store({required List<Map<String, dynamic>> media, String status = 'completed'}) {
      calls = [];
      confirmBody = null;
      final api = DjobsApi(
        ApiClient(
          MemoryTokenStore(),
          client: MockClient((r) async {
            calls.add('${r.method} ${r.url.path.replaceFirst('/v1', '')}');
            if (r.url.path.endsWith('/jobs/media')) return _json({'media': {'id': 'up${calls.length}'}}, 201);
            if (r.url.path.endsWith('/confirm')) {
              confirmBody = jsonDecode(r.body) as Map<String, dynamic>;
              return _json({'data': {'status': 'rated'}});
            }
            if (r.url.path.endsWith('/cases')) return _json({'data': []});
            return _json({'data': {'status': status, 'media': media}});
          }),
        ),
      );
      final s = JobStore(api: api)
        ..job = (Job(id: 'L9', category: 'plumbing', desc: 'Leak', urgency: 'Today', postedAt: DateTime(2026, 12, 1), status: JobStatus.completed)
          ..serverId = 'j9'
          ..serverRef = 'DJB-9'
          ..artisanId = artisans.first.id
          ..estimate = 300
          ..finalFee = 300
          ..paid = 330
          ..media = [...media]
          ..mediaAt = DateTime.now()
          ..disputed = status == 'disputed');
      return s;
    }

    Widget app(JobStore s, Widget home) => MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: s.api!),
        ChangeNotifierProvider<JobStore>.value(value: s),
        ChangeNotifierProvider<AuthStore>(create: (_) => AuthStore(MockAuthService())),
        ChangeNotifierProvider<CaseStore>(create: (_) => CaseStore()),
      ],
      child: MaterialApp(home: home),
    );

    testWidgets('completed: the artisan’s work photos are shown before confirming, with "Add your photos"', (t) async {
      _size(t);
      final s = store(media: [_m('b1', 'photo', 'request'), _m('w1', 'photo', 'work_done'), _m('w2', 'video', 'work_done')]);
      await t.pumpWidget(app(s, TrackingScreen()));
      await _settle(t);
      final first = artisans.first.first;
      expect(find.text('Check the work'), findsOneWidget);
      expect(find.text('Look at $first’s photos of the work before you confirm.'), findsOneWidget);
      expect(find.text('WORK DONE'), findsOneWidget);
      expect(find.text('BEFORE'), findsOneWidget);
      expect(find.text('Add your photos'), findsOneWidget);
      expect(find.text('Confirm & rate'), findsOneWidget);

      await t.tap(find.text('Add your photos'));
      await _settle(t);
      expect(find.text('Add photos of the finished work'), findsOneWidget);
      final send = find.widgetWithText(GestureDetector, 'Send photos');
      expect(send, findsWidgets, reason: 'shown, but waits for a picture');
      await t.binding.handlePopRoute();
      await _settle(t);
      expect(calls.where((c) => c.contains('after-media')), isEmpty);
    });

    testWidgets('no work photos: the customer is told to check the work themselves', (t) async {
      _size(t);
      final s = store(media: const []);
      await t.pumpWidget(app(s, TrackingScreen()));
      await _settle(t);
      expect(find.textContaining('didn’t add photos of the work'), findsOneWidget);
    });

    testWidgets('a complaint is open: no "Confirm & rate", photos can still be added', (t) async {
      _size(t);
      final s = store(media: [_m('w1', 'photo', 'work_done')], status: 'disputed');
      await t.pumpWidget(app(s, TrackingScreen()));
      await _settle(t);
      expect(find.text('Your complaint is open'), findsOneWidget);
      expect(find.text('Confirm & rate'), findsNothing);
      expect(find.text('Add your photos'), findsOneWidget);
    });

    testWidgets('confirm & rate: optional photos go up first and their ids go with the rating', (t) async {
      _size(t);
      final dir = Directory.systemTemp.createTempSync('djobs_rate');
      final f = File('${dir.path}/after.jpg')..writeAsBytesSync([1, 2, 3]);
      final s = store(media: [_m('w1', 'photo', 'work_done')]);
      await t.pumpWidget(app(s, ReviewScreen()));
      await _settle(t);
      expect(find.text('WORK DONE'), findsOneWidget);
      await t.tap(find.text('Add photos (optional)'));
      await _settle(t);
      expect(find.text('Your photos of the finished work'), findsOneWidget);

      // A photo picked earlier (e.g. on "Report a problem") is waiting here.
      WorkDrafts.keep('after:j9', [DraftMedia(kind: 'photo', path: f.path)]);
      await t.pumpWidget(app(s, ReviewScreen(key: UniqueKey())));
      await _settle(t);
      expect(find.text('Submit review with 1 picture'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('Submit review with 1 picture'));
        for (var i = 0; i < 40 && confirmBody == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await _settle(t);
      expect(calls.where((c) => c.startsWith('POST')).toList(), ['POST /jobs/media', 'POST /jobs/j9/confirm']);
      expect(confirmBody!['media'], hasLength(1));
      expect(confirmBody!['rating'], 5);
      expect(s.job!.status, JobStatus.rated);
      expect(WorkDrafts.of('after:j9'), isEmpty);
    });

    testWidgets('confirm & rate without photos sends no media', (t) async {
      _size(t);
      final s = store(media: const []);
      await t.pumpWidget(app(s, ReviewScreen()));
      await _settle(t);
      await t.tap(find.text('Submit review'));
      await _settle(t);
      expect(confirmBody!.containsKey('media'), isFalse);
      expect(s.job!.status, JobStatus.rated);
    });
  });
}
