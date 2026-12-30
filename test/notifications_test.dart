import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/notifications/notifications.dart';

http.Response _j(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json'});

Map<String, dynamic> _n(String id, String title, {bool read = false, String type = 'job', int hoursAgo = 1}) => {
  'id': id,
  'type': type,
  'title': title,
  'body': 'Body of $title',
  'data': {'job_id': 'j1'},
  'read_at': read ? '2026-12-30T10:00:00Z' : null,
  'created_at': DateTime.now().subtract(Duration(hours: hoursAgo)).toUtc().toIso8601String(),
};

void main() {
  test('reads notifications and the unread number in the shapes the server may send', () {
    final a = AppNote.from(_n('1', 'Kofi accepted your job'))!;
    expect(a.unread, isTrue);
    expect(a.type, 'job');
    expect(AppNote.from({'id': '2', 'data': {'title': 'Paid', 'message': '₵250'}})!.body, '₵250');
    expect(AppNote.from({'id': '3'}), isNull);
    expect(NotificationsStore.countFrom({'data': {'count': 4}}), 4);
    expect(NotificationsStore.countFrom({'count': 2}), 2);
    expect(NotificationsStore.countFrom({'data': 7}), 7);
    expect(NotificationsStore.countFrom({}), 0);
  });

  group('screen', () {
    late List<String> calls;
    Future<NotificationsStore> pump(WidgetTester t, http.Response Function(http.Request r) answer) async {
      calls = [];
      final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
        calls.add('${r.method} ${r.url.path.replaceFirst('/v1', '')}${r.url.query.isEmpty ? '' : '?${r.url.query}'}');
        return answer(r);
      })));
      final store = NotificationsStore(api);
      t.view.physicalSize = const Size(390, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MultiProvider(
        providers: [Provider<DjobsApi>.value(value: api), ChangeNotifierProvider.value(value: store)],
        child: const MaterialApp(home: NotificationsScreen(side: 'artisan')),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(seconds: 1));
      return store;
    }

    http.Response list(http.Request r) {
      if (r.url.path.endsWith('/unread')) return _j({'data': {'count': 1}});
      if (r.method == 'POST') return _j({'data': {}});
      if (r.url.queryParameters['unread'] == '1') return _j({'data': [_n('a', 'You got the job')]});
      return _j({
        'data': [_n('a', 'You got the job'), _n('b', 'You have been paid ₵250', read: true, type: 'payment', hoursAgo: 30)],
        'meta': {'current_page': 1, 'last_page': 1},
      });
    }

    testWidgets('newest first, grouped by day, for this side; tap marks one read', (t) async {
      final store = await pump(t, list);
      expect(calls.first, 'GET /me/notifications?as=artisan');
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('YESTERDAY'), findsOneWidget);
      expect(find.text('You got the job'), findsOneWidget);
      expect(store.unread('artisan'), 1);
      await t.tap(find.text('You got the job'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 400));
      expect(calls, contains('POST /me/notifications/a/read'));
      expect(store.unread('artisan'), 0);
    });

    testWidgets('Mark all read; the Unread tab asks for unread only', (t) async {
      final store = await pump(t, list);
      await t.tap(find.text('Mark all read'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 400));
      expect(calls, contains('POST /me/notifications/read-all'));
      expect(store.unread('artisan'), 0);
      await t.tap(find.text('Unread'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 600));
      expect(calls, contains('GET /me/notifications?as=artisan&unread=1'));
    });

    testWidgets('nothing yet: all caught up', (t) async {
      await pump(t, (r) => r.url.path.endsWith('/unread') ? _j({'count': 0}) : _j({'data': []}));
      expect(find.text('You’re all caught up'), findsOneWidget);
    });

    testWidgets('the server has no notifications yet (404): "coming soon", no error', (t) async {
      final store = await pump(t, (r) => _j({'detail': 'Not found'}, 404));
      expect(find.text('Notifications are coming soon'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(store.unread('artisan'), 0);
    });

    testWidgets('the list fails: a clear message and Try again', (t) async {

      await pump(t, (r) => _j({'detail': 'Server trouble'}, 500));
      expect(find.text('Couldn’t load'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('marking read fails: it goes back to unread', (t) async {
      final store = await pump(t, (r) => r.method == 'POST' ? _j({'detail': 'nope'}, 500) : list(r));
      await t.tap(find.text('You got the job'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 400));
      expect(store.unread('artisan'), 1);
    });
  });

  testWidgets('the bell shows the count, 99+ when large, nothing at 0', (t) async {
    Widget bell(int n) => MaterialApp(home: Scaffold(body: Center(child: BellBadge(count: n, child: const Icon(Icons.notifications)))));
    await t.pumpWidget(bell(3));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('3'), findsOneWidget);
    await t.pumpWidget(bell(150));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('99+'), findsOneWidget);
    await t.pumpWidget(bell(0));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('99+'), findsNothing);
  });
}
