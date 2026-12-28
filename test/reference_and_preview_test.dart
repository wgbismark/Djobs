import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/artisan_reference.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/widgets/reference_status.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/widgets/photo_preview.dart';

const _askText = 'Give your partner manager the name and phone number of a reference person to keep getting new jobs.';

Map<String, dynamic> _block({bool required = false, int after = 5, int done = 2, Map<String, dynamic>? person}) => {
  'required': required,
  'after_jobs': after,
  'jobs_done': done,
  'reference': person,
};

SessionStore _session(Map<String, dynamic>? block, {String phone = '0302 555 777'}) {
  final s = SessionStore()
    ..me = ArtisanProfile(id: 'a1', name: 'Kwame Mensah', email: '', verification: Verification.verified);
  s.me!
    ..partnerManagerName = 'Ama Services'
    ..partnerManagerPhone = phone
    ..reference = ArtisanReference.parse(block);
  return s;
}

Widget _host(SessionStore s, Widget child, {DjobsApi? api, double width = 390}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<SessionStore>.value(value: s),
    if (api != null) Provider<DjobsApi>.value(value: api),
  ],
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 800)),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ),
);

// A real 1×1 PNG, so the picture decodes.
final _png = Uint8List.fromList(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII='));

void main() {
  group('reference block', () {
    test('parsed from GET /artisans/me/reference, wrapped or not', () {
      final r = ArtisanReference.parse(_block(person: {'name': 'Kofi Mensah', 'phone_verified': true, 'checked_by_partner_manager': false}))!;
      expect(r.required, isFalse);
      expect(r.left, 3);
      expect(r.entered, isTrue);
      expect(r.name, 'Kofi Mensah');
      expect(r.phoneVerified, isTrue);
      expect(r.checked, isFalse);
      expect(r.showProgress, isTrue);
      expect(ArtisanReference.parse({'data': _block(done: 7)})!.left, 0);
      expect(ArtisanReference.parse(_block(after: 0))!.ruleOn, isFalse);
      expect(ArtisanReference.parse(null), isNull);
      expect(ArtisanReference.parse(_block(person: {'name': 'X', 'checked_by_partner_manager': true}))!.showProgress, isFalse);
    });

    test('GET /artisans/me brings the reference and the partner manager’s office phone', () {
      final s = SessionStore()..me = ArtisanProfile(id: 'a1', name: 'K', email: '');
      s.updateFromServerProfile({
        'partner_manager': {'business_name': 'Ama Services', 'account_code': 'PM-1', 'office_phone': '0302555777'},
        'reference': _block(required: true, done: 5),
      });
      expect(s.me!.partnerManagerPhone, '0302555777');
      expect(s.me!.reference!.required, isTrue);
    });
  });

  group('home', () {
    testWidgets('from day one: progress card with the exact words', (t) async {
      await t.pumpWidget(_host(_session(_block()), const ReferenceStatus(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Reference person'), findsOneWidget);
      expect(find.text('2 of 5 jobs done'), findsOneWidget);
      expect(find.text('3 jobs left'), findsOneWidget);
      expect(
        find.text('Reference person: 2 of 5 jobs done. Before job 5, give your partner manager the name and phone number of someone who knows you well.'),
        findsOneWidget,
      );
      expect(find.text(_askText), findsNothing);
    });

    testWidgets('after_jobs 0: the rule is off, nothing shows', (t) async {
      await t.pumpWidget(_host(_session(_block(after: 0, required: true)), const ReferenceStatus(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Reference person'), findsNothing);
      expect(find.text(_askText), findsNothing);
    });

    testWidgets('due, no reference yet: red banner with a Call button, no way to close it', (t) async {
      await t.pumpWidget(_host(_session(_block(required: true, done: 5)), const ReferenceStatus(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Reference person needed'), findsOneWidget);
      expect(find.text(_askText), findsOneWidget);
      expect(find.text('Call Ama Services'), findsOneWidget);
      expect(find.textContaining('You can finish the jobs you already have'), findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
    });

    testWidgets('due, no office phone: no Call button, the partner manager is named', (t) async {
      await t.pumpWidget(_host(_session(_block(required: true, done: 5), phone: ''), const ReferenceStatus(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('Call'), findsNothing);
      expect(find.text('Your partner manager: Ama Services'), findsOneWidget);
    });

    testWidgets('due, entered but not finished: "checking your reference person, [name]"', (t) async {
      await t.pumpWidget(_host(_session(_block(required: true, done: 5, person: {'name': 'Kofi Mensah', 'phone_verified': true, 'checked_by_partner_manager': false})), const ReferenceStatus(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Your partner manager is checking your reference person, Kofi Mensah.'), findsOneWidget);
      expect(find.text('Call Ama Services'), findsNothing);
    });

    testWidgets('checked: nothing on the home screen; the profile says checked ✓', (t) async {
      final s = _session(_block(done: 6, person: {'name': 'Kofi Mensah', 'checked_by_partner_manager': true}));
      await t.pumpWidget(_host(s, const Column(children: [ReferenceStatus(load: false), ReferenceProfileLine()])));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Reference person needed'), findsNothing);
      expect(find.text('2 of 5 jobs done'), findsNothing);
      expect(find.text('Kofi Mensah, checked ✓'), findsOneWidget);
    });

    testWidgets('the banner fits a small phone with big text', (t) async {
      t.view.physicalSize = const Size(320, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(320, 900), textScaler: TextScaler.linear(1.3)),
        child: _host(_session(_block(required: true, done: 5)), const ReferenceStatus(load: false), width: 320),
      ));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });

    testWidgets('loads from the server and follows the answer', (t) async {
      final s = _session(null);
      final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
        expect(r.url.path, endsWith('/artisans/me/reference'));
        return http.Response(jsonEncode({'data': _block(required: true, done: 5)}), 200, headers: {'content-type': 'application/json'});
      })));
      await t.pumpWidget(_host(s, const ReferenceStatus(), api: api));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text(_askText), findsOneWidget);
    });

    testWidgets('job done: how many jobs are left', (t) async {
      await t.pumpWidget(_host(_session(_block(done: 4)), const ReferenceJobsLeft(load: false)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('1 job left before you need your reference.'), findsOneWidget);
    });
  });

  group('photo preview', () {
    Future<PhotoChoice? Function()> open(WidgetTester t) async {
      PhotoChoice? got;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(body: TextButton(onPressed: () async => got = await previewPhoto(c, _png, title: 'Use this work photo?'), child: const Text('pick'))),
        ),
      ));
      return () => got;
    }

    testWidgets('see it first: use it, take another, or close and nothing is sent', (t) async {
      final got = await open(t);

      await t.pump();
      for (final (tap, want) in [('Use this photo', PhotoChoice.use), ('Take another', PhotoChoice.again)]) {
        await t.tap(find.text('pick'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(find.text('Use this work photo?'), findsOneWidget);
        await t.tap(find.text(tap));
        await t.pump(const Duration(milliseconds: 500));
        expect(got(), want);
      }
      await t.tap(find.text('pick'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.byTooltip('Close'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Use this work photo?'), findsNothing);
    });

    testWidgets('an added photo opens full size; removing it asks first', (t) async {
      bool? removed;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(body: TextButton(onPressed: () async => removed = await viewPhoto(c, MemoryImage(_png), title: 'Work photo'), child: const Text('view'))),
        ),
      ));
      await t.tap(find.text('view'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Remove this photo'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Remove this photo?'), findsOneWidget);
      await t.tap(find.text('Keep it'));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Work photo'), findsOneWidget, reason: 'kept, still looking at it');
      await t.tap(find.text('Remove this photo'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.text('Remove'));
      await t.pump(const Duration(milliseconds: 800));
      expect(removed, isTrue);
    });
  });
}
