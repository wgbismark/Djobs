import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/update/update_gate.dart';

void main() {
  test('the push token goes to POST /me/devices; sign-out calls DELETE /me/devices/{device_id}', () async {
    final seen = <String>[];
    Map? body;
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
      seen.add('${r.method} ${r.url.path}');
      if (r.method == 'POST') body = jsonDecode(r.body) as Map;
      return http.Response('{"data":{}}', 200, headers: {'content-type': 'application/json'});
    })));
    await api.registerDevice(token: 'tok', platform: 'android', appVersion: '1.0.32', deviceId: 'dev1');
    await api.removeDevice('dev1');
    expect(seen, ['POST /v1/me/devices', 'DELETE /v1/me/devices/dev1']);
    expect(body, {'token': 'tok', 'platform': 'android', 'app_version': '1.0.32', 'device_id': 'dev1'});
  });

  testWidgets('a job push shows as a banner; tap or swipe up closes it', (t) async {
    var taps = 0, gone = 0;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PushBanner(
          note: const PushNote('Kofi accepted your job', 'He is on his way to East Legon.', {'type': 'job', 'job_id': 'j1'}),
          onTap: () => taps++,
          onDismiss: () => gone++,
        ),
      ),
    ));
    expect(find.text('Kofi accepted your job'), findsOneWidget);
    expect(find.text('He is on his way to East Legon.'), findsOneWidget);
    expect(find.text('now'), findsOneWidget);
    await t.tap(find.text('Kofi accepted your job'));
    expect(taps, 1);
    await t.fling(find.text('Kofi accepted your job'), const Offset(0, -300), 1500);
    await t.pumpAndSettle();
    expect(gone, 1);
  });
}
