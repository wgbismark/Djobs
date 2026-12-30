import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/update/push.dart';

/// A pretend phone: iPhone or Android, with Apple's token arriving after [apnsAfter] asks.
class FakePlatform extends PushPlatform {
  FakePlatform({
    this.ios = true,
    this.apnsAfter = 0,
    this.tokenFails = false,
    this.allow = true,
  });
  final bool ios, allow;
  int apnsAfter;
  bool tokenFails;
  int apnsAsks = 0, tokenAsks = 0, deletes = 0;
  final subscribed = <String>[];
  final refresh = StreamController<String>.broadcast();

  @override
  bool get isIOS => ios;
  @override
  Future<String?> apnsToken() async => ++apnsAsks > apnsAfter ? 'apns' : null;
  @override
  Future<String?> token() async {
    tokenAsks++;
    if (tokenFails) throw Exception('[firebase_messaging/apns-token-not-set]');
    return 'fcm-1';
  }

  @override
  Future<void> subscribe(String topic) async {
    if (ios && apnsAsks <= apnsAfter)
      throw Exception('[firebase_messaging/apns-token-not-set]');
    subscribed.add(topic);
  }

  @override
  Stream<String> get tokenRefresh => refresh.stream;
  @override
  Future<void> deleteToken() async => deletes++;
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<String> appVersion() async => '1.0.34';
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late List<String> calls;
  late List<Map> bodies;
  DjobsApi api() => DjobsApi(
    ApiClient(
      MemoryTokenStore(),
      client: MockClient((r) async {
        calls.add('${r.method} ${r.url.path.replaceFirst('/v1', '')}');
        if (r.body.isNotEmpty) bodies.add(jsonDecode(r.body) as Map);
        return http.Response(
          '{"data":{}}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    ),
  );

  setUp(() async {
    calls = [];
    bodies = [];
    await UpdatePush.reset();
    UpdatePush.isReady = () => true;
    UpdatePush.apnsStep = const Duration(milliseconds: 1);
    UpdatePush.apnsTries = 5;
  });
  tearDown(UpdatePush.reset);

  test(
    'iPhone: waits for Apple\'s token, then joins the update topic',
    () async {
      final p = FakePlatform(apnsAfter: 3);
      UpdatePush.platform = p;
      expect(await UpdatePush.subscribeTopic(), isTrue);
      expect(p.apnsAsks, 4);
      expect(p.subscribed, ['app-update']);
      expect(UpdatePush.topicPending, isFalse);
    },
  );

  test('iPhone: no Apple token yet → nothing thrown, retried after notifications are allowed', () async {
    final p = FakePlatform(apnsAfter: 1000);
    UpdatePush.platform = p;
    expect(await UpdatePush.subscribeTopic(), isFalse);
    expect(p.subscribed, isEmpty);
    expect(UpdatePush.topicPending, isTrue);
    p.apnsAfter = 0; // Apple answers once permission is granted
    await UpdatePush.askAfterSignIn();
    expect(p.subscribed, ['app-update']);
    expect(UpdatePush.topicPending, isFalse);
  });

  test(
    'iPhone: refused notifications → no retry storm, still pending',
    () async {
      final p = FakePlatform(apnsAfter: 1000, allow: false);
      UpdatePush.platform = p;
      await UpdatePush.subscribeTopic();
      final asks = p.apnsAsks;
      await UpdatePush.askAfterSignIn();
      expect(p.apnsAsks, asks, reason: 'not allowed: no new attempt');
      expect(UpdatePush.topicPending, isTrue);
    },
  );

  test(
    'iPhone: a pending topic is joined when Firebase gives a new token',
    () async {
      final p = FakePlatform(apnsAfter: 1000);
      UpdatePush.platform = p;
      await UpdatePush.subscribeTopic();
      p.apnsAfter = 0;
      p.refresh.add('fcm-2');
      await _flush();
      expect(p.subscribed, ['app-update']);
    },
  );

  test('iPhone: the first getToken fails, the refresh listener still registers the token', () async {
    final p = FakePlatform(apnsAfter: 0, tokenFails: true);
    UpdatePush.platform = p;
    await UpdatePush.register(api());
    expect(calls, isEmpty, reason: 'no token yet');
    p.refresh.add('fcm-late');
    await _flush();
    expect(calls, ['POST /me/devices']);
    expect(bodies.single['token'], 'fcm-late');
    expect(bodies.single['platform'], 'ios');
  });

  test('iPhone: no Apple token at all → getToken is not even called, the listener waits', () async {
    final p = FakePlatform(apnsAfter: 1000);
    UpdatePush.platform = p;
    await UpdatePush.register(api());
    expect(p.tokenAsks, 0);
    p.refresh.add('fcm-3');
    await _flush();
    expect(bodies.single['token'], 'fcm-3');
  });

  test('sign-out: device removed, token deleted, topic joined again after Apple\'s token', () async {
    final p = FakePlatform(apnsAfter: 2);
    UpdatePush.platform = p;
    await UpdatePush.signedOut(api());
    expect(calls.first, startsWith('DELETE /me/devices/'));
    expect(p.deletes, 1);
    expect(p.subscribed, ['app-update']);
  });

  test(
    'sign-out: a token change after sign-out is not sent to the backend',
    () async {
      final p = FakePlatform();
      UpdatePush.platform = p;
      await UpdatePush.register(api());
      await UpdatePush.signedOut(api());
      calls.clear();
      p.refresh.add('fcm-after');
      await _flush();
      expect(calls, isEmpty);
    },
  );

  test('Android: unchanged, no waiting for Apple', () async {
    final p = FakePlatform(ios: false, apnsAfter: 1000);
    UpdatePush.platform = p;
    expect(await UpdatePush.subscribeTopic(), isTrue);
    await UpdatePush.register(api());
    expect(p.apnsAsks, 0);
    expect(p.subscribed, ['app-update']);
    expect(bodies.single['platform'], 'android');
    expect(bodies.single['token'], 'fcm-1');
  });

  test('without Firebase nothing happens', () async {
    final p = FakePlatform();
    UpdatePush.platform = p;
    UpdatePush.isReady = () => false;
    await UpdatePush.subscribeTopic();
    await UpdatePush.register(api());
    await UpdatePush.signedOut(api());
    expect(p.subscribed, isEmpty);
    expect(calls, isEmpty);
  });
}
