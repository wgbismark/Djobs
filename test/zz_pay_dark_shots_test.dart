import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/face_capture_screen.dart';
import 'package:djobs/core/payments/payment_history.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/customer/screens/account/my_payments_screen.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Dark-mode screenshots of the payment screens (run with OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('payment dark shots', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() async {
      final f = File('${Platform.environment['LOCALAPPDATA']}/Pub/Cache/hosted/pub.dev/material_symbols_icons-4.2960.0/lib/fonts/MaterialSymbolsRounded.ttf');
      await (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())))).load();
    });
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(720, 1520);
    addTearDown(t.view.reset);

    final pay = {'amount': 25000, 'status': 'succeeded', 'purpose': 'job_escrow', 'network': 'mtn', 'created_at': '2026-12-20T10:00:00Z', 'reference': 'DJ-123'};
    final client = MockClient((r) async {
      final p = r.url.path;
      Object body = {'data': {}};
      if (p.endsWith('/payments/options')) body = {'data': {'networks': ['mtn', 'telecel', 'airteltigo'], 'card': false, 'bank_payouts': false}};
      if (p.endsWith('/jobs')) body = {'data': [{'id': 'j1', 'status': 'completed', 'fee': 25000, 'category': 'plumbing'}]};
      if (p.endsWith('/payout-account')) body = {'data': {'label': 'MTN MoMo', 'wallet': '024 *** 4567', 'method': 'momo'}};
      if (p.endsWith('/refunds')) body = {'data': [{'amount': 5000, 'status': 'pending', 'reason': 'Booking cancelled', 'needs_wallet': true}]};
      if (p.endsWith('/payments') || p.endsWith('/artisan/payments')) body = {'data': [pay, {...pay, 'status': 'pending', 'purpose': 'tip'}, {...pay, 'status': 'failed'}]};
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: client));

    Future<void> shoot(String name, Widget home) async {
      final key = GlobalKey();
      await t.pumpWidget(Provider<DjobsApi>.value(
        value: api,
        child: MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(), home: RepaintBoundary(key: key, child: home)),
      ));
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    DJ.setDark(true);
    await shoot('payout_artisan', const PaymentSettingsScreen(artisan: true));
    await shoot('methods_customer', const PaymentSettingsScreen(artisan: false));
    await shoot('history_artisan', const PaymentHistoryScreen(artisan: true));
    await shoot('my_payments', const MyPaymentsScreen());
    await shoot('face_capture', const FaceCaptureScreen());
    DJ.setDark(false);
  });
}
