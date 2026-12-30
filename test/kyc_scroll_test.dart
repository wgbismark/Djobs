import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/role_store.dart';

void main() {
  testWidgets('documents step: opens without errors; Continue scrolls to the missing Ghana Card', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = SessionStore()
      ..me = ArtisanProfile(id: 'a', name: 'Kwame Mensah', email: '', phone: '0244123456', districtCode: 'GA-ADE', termsVersion: '1');
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => http.Response('{"detail":"Not found"}', 404, headers: {'content-type': 'application/json'}))));
    await t.pumpWidget(MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: api),
        ChangeNotifierProvider<SessionStore>.value(value: session),
        ChangeNotifierProvider<RoleStore>(create: (_) => RoleStore()),
      ],
      child: const MaterialApp(home: KycScreen()),
    ));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull, reason: 'the whole form lays out');

    await t.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await t.pump(const Duration(seconds: 1));
    final card = find.text('Ghana Card number');
    expect(card, findsOneWidget, reason: 'built even while off screen');
    expect(t.getRect(card).bottom, lessThan(0));

    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    final r = t.getRect(card);
    expect(r.top, greaterThanOrEqualTo(0));
    expect(r.bottom, lessThan(640));
    expect(t.takeException(), isNull);
  });
}
