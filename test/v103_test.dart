import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/chat/chat_screen.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/payments/pay_sheet.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/core/support/support.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/customer/state/job_store.dart';

http.Response ok(Object b, [int s = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json'});

Future<DjobsApi> signedIn(Future<http.Response> Function(http.Request) h) async {
  final c = ApiClient(MemoryTokenStore(), client: MockClient(h));
  await c.saveTokens({'access_token': 'a', 'refresh_token': 'r'});
  return DjobsApi(c);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('support number is the new one only', () {
    expect(supportNumber, '020 181 3106');
    expect(supportDial, '+233201813106');
  });

  test('payments: every 3 s for a minute, then every 12 s; "returned" is not success', () {
    expect(paymentPollGap(const Duration(seconds: 10)), const Duration(seconds: 3));
    expect(paymentPollGap(const Duration(seconds: 61)), const Duration(seconds: 12));
    expect(paymentOk({'status': 'succeeded', 'returned': false}), isTrue);
    expect(paymentOk({'status': 'succeeded', 'returned': true}), isFalse);
    expect(paymentFinal({'status': 'pending', 'checking': true}), isFalse);
    expect(paymentFinal({'status': 'expired'}), isTrue);
  });

  testWidgets('a timed-out payment is sent again with the same key; "Try again" makes a new one', (t) async {
    t.view.physicalSize = const Size(720, 1520);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final keys = <String>[];
    var call = 0;
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((_) async => ok({}))));
    Json? end;
    await t.pumpWidget(Provider.value(
      value: api,
      child: MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              end = await runPayment(context, (key) async {
                keys.add(key);
                call++;
                if (call == 1) throw const ApiException(0, 'offline'); // the request timed out
                return {
                  'payment': {'id': 'p$call', 'status': call == 2 ? 'failed' : 'succeeded', 'returned': false, 'amount': 25800, 'message': call == 2 ? 'Not approved.' : null},
                };
              });
            },
            child: const Text('pay'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('pay'));
    await t.pump(const Duration(seconds: 3)); // the wait before resending
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Not approved.'), findsOneWidget);
    expect(keys[1], keys[0]); // same key after the timeout
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(keys[2], isNot(keys[1])); // a new key for a new attempt
    expect(find.text('Paid'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(end?['status'], 'succeeded');
  });

  testWidgets('a payment approved too late shows the refund message, not success', (t) async {
    t.view.physicalSize = const Size(720, 1520);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((_) async => ok({}))));
    await t.pumpWidget(Provider.value(
      value: api,
      child: MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => watchPayment(context, {'id': 'p', 'status': 'succeeded', 'returned': true, 'amount': 100, 'message': 'It came too late. We’re sending it back.'}),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Your money is being returned'), findsOneWidget);
    expect(find.text('It came too late. We’re sending it back.'), findsOneWidget);
    expect(find.text('Paid'), findsNothing);
  });

  test('artisan cancel: sends the reason, reports the count, and explains 409', () async {
    var arrived = false;
    String? sent;
    final api = await signedIn((r) async {
      if (r.url.path.endsWith('/artisan-cancel')) {
        sent = (jsonDecode(r.body) as Map)['reason'] as String;
        return arrived ? ok({'detail': 'Arrived'}, 409) : ok({'cancels': {'in_last_days': 30, 'count': 2, 'limit': 3, 'paused': false}});
      }
      return ok({'online': true, 'data': []});
    });
    final w = WorkStore(api: api)..locateOnline = () async => throw 'no gps';
    w.job = ArtJob(id: 'DJB-9', customer: 'Ama', area: 'Osu', address: 'Osu', km: 1, category: 'plumbing', desc: 'x', urgency: 'Today')
      ..serverId = 'j9'
      ..status = ArtStatus.accepted;
    Json? counts;
    expect(await w.cancelAsArtisan('I’m sick', onCount: (c) => counts = c), isNull);
    expect(sent, 'I’m sick');
    expect(counts?['count'], 2);
    expect(w.job!.status, ArtStatus.cancelled);
    arrived = true;
    w.job!.status = ArtStatus.arrived;
    expect(await w.cancelAsArtisan('late'), contains('support'));
    w.dispose();
  });

  test('when the artisan cancels, the customer follows the reposted request', () async {
    final api = await signedIn((r) async {
      if (r.url.path.endsWith('/jobs/old')) return ok({'data': {'id': 'old', 'ref': 'DJB-1', 'status': 'cancelled', 'cancelled_by': 'artisan', 'reposted_as': 'new'}});
      if (r.url.path.endsWith('/jobs/new')) return ok({'data': {'id': 'new', 'ref': 'DJB-2', 'status': 'open', 'category': 'plumbing', 'description': 'Leak'}});
      return ok({'data': []});
    });
    final s = JobStore(api: api);
    s.job = Job(id: 'DJB-1', category: 'plumbing', desc: 'Leak', urgency: 'Today', postedAt: DateTime.now())
      ..real = true
      ..serverId = 'old'
      ..serverRef = 'DJB-1'
      ..status = JobStatus.accepted;
    s.followLive();
    await Future<void>.delayed(const Duration(seconds: 7));
    expect(s.job!.serverRef, 'DJB-2');
    expect(s.job!.repostedFrom, 'DJB-1');
    expect(s.inbox.first.title, 'Your artisan cancelled');
    s.dispose();
  });

  testWidgets('chat: shows messages, sends text, and a closed chat has no input box', (t) async {
    t.view.physicalSize = const Size(720, 1520);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    var open = true;
    final sent = <String>[];
    final api = await signedIn((r) async {
      if (r.method == 'POST') {
        final text = (jsonDecode(r.body) as Map)['text'] as String;
        sent.add(text);
        return ok({'data': {'id': '2', 'from': 'customer', 'kind': 'text', 'text': text, 'sent_at': DateTime.now().toIso8601String()}}, 201);
      }
      return ok({
        'open': open,
        'data': [
          {'id': '1', 'from': 'artisan', 'kind': 'text', 'text': 'I’m at the gate', 'sent_at': DateTime.now().toIso8601String(), 'read_at': null},
        ],
      });
    });
    final rt = Realtime(api, host: '', key: '');
    Widget app() => MultiProvider(
      providers: [Provider.value(value: api), ChangeNotifierProvider.value(value: rt)],
      child: MaterialApp(theme: buildTheme(), home: ChatScreen(key: UniqueKey(), jobId: 'j1', me: 'customer', other: 'Kofi')),
    );
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('I’m at the gate'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Blue gate, near the church');
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Symbols.send_rounded));
    await t.pumpAndSettle();
    expect(sent, ['Blue gate, near the church']);
    expect(find.text('Blue gate, near the church'), findsOneWidget);
    open = false;
    await t.pumpWidget(app());
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('This chat is closed'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  test('live connection: subscribes with the server’s signature and passes events on', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscribed = Completer<Map<dynamic, dynamic>>();
    server.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.add(jsonEncode({'event': 'pusher:connection_established', 'data': jsonEncode({'socket_id': '1.2', 'activity_timeout': 30})}));
      ws.listen((raw) {
        final m = jsonDecode(raw as String) as Map;
        if (m['event'] == 'pusher:subscribe') {
          subscribed.complete(m['data'] as Map);
          ws.add(jsonEncode({'event': 'pusher_internal:subscription_succeeded', 'channel': 'private-user.u1', 'data': '{}'}));
          ws.add(jsonEncode({'event': '.message.created', 'channel': 'private-user.u1', 'data': jsonEncode({'job_id': 'j1', 'message_id': 'm9'})}));
        }
      });
    });
    String? authBody;
    final api = await signedIn((r) async {
      authBody = r.body;
      return ok({'auth': 'key:sig'});
    });
    final rt = Realtime(api, host: '127.0.0.1', key: 'k', port: server.port, scheme: 'ws');
    final event = rt.events.first;
    rt.start('u1');
    expect((await subscribed.future)['auth'], 'key:sig');
    expect(authBody, allOf(contains('socket_id'), contains('1.2'), contains('private-user.u1')));
    final e = await event.timeout(const Duration(seconds: 5));
    expect(e.name, 'message.created');
    expect(e.jobId, 'j1');
    expect(rt.connected, isTrue);
    rt.dispose();
    await server.close(force: true);
  });
}
