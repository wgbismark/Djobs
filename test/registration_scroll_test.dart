import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';

DjobsApi _api() => DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
  if (r.url.path.endsWith('/artisans/registration-options')) {
    return http.Response(
      jsonEncode({
        'terms_version': '1',
        'regions': [
          {'code': 'GA', 'name': 'Greater Accra'},
        ],
        'districts': [
          {'code': 'GA-ADE', 'name': 'Adentan', 'region': 'GA'},
        ],
        'trades': [
          {
            'code': 'plumbing',
            'name': 'Plumbing',
            'skills': [
              {'code': 'p0', 'name': 'Leak repair', 'popular': true, 'keywords': []},
            ],
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
  return http.Response('{"detail":"Not found"}', 404, headers: {'content-type': 'application/json'});
})));

void main() {
  // A small phone (iPhone SE / small Android), where the form is much taller than the screen.
  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets('Continue with a field missing scrolls back to it (${size.width.toInt()}×${size.height.toInt()})', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final session = SessionStore()..me = ArtisanProfile(id: 'a', name: '', email: '');
      await t.pumpWidget(MultiProvider(
        providers: [
          Provider<DjobsApi>.value(value: _api()),
          ChangeNotifierProvider<SessionStore>.value(value: session),
        ],
        child: MaterialApp(home: ProfileSetupScreen()),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(seconds: 1));

      // Go to the bottom of the form first, so the name fields are far off screen.
      await t.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await t.pump(const Duration(seconds: 1));
      final name = find.text('First name');
      expect(t.getRect(name).bottom, lessThan(0), reason: 'the name field is above the screen now');

      await t.tap(find.text('Continue'));
      await t.pump();

      await t.pump();
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 60));
      }
      final r = t.getRect(name);
      expect(r.top, greaterThanOrEqualTo(0), reason: 'scrolled back up to the missing name');
      expect(r.bottom, lessThan(size.height), reason: 'and it is on screen');
      expect(t.takeException(), isNull);
    });
  }
}

