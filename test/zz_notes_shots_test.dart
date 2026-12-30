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
import 'package:djobs/core/notifications/notifications.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Screenshots of the notifications screen, light and dark (OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('notification shots', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() async {
      final f = File('${Platform.environment['LOCALAPPDATA']}/Pub/Cache/hosted/pub.dev/material_symbols_icons-4.2960.0/lib/fonts/MaterialSymbolsRounded.ttf');
      await (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())))).load();
    });
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(780, 1500);
    addTearDown(t.view.reset);
    Map<String, dynamic> n(String id, String type, String title, String body, int h, {bool read = false}) => {
      'id': id, 'type': type, 'title': title, 'body': body, 'read_at': read ? '2026-12-30T10:00:00Z' : null,
      'created_at': DateTime.now().subtract(Duration(hours: h)).toUtc().toIso8601String(),
    };
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => http.Response(jsonEncode(r.url.path.endsWith('/unread') ? {'count': 2} : {'data': [
      n('1', 'job', 'You got the job', 'Ama booked you for “Kitchen sink leaking”. Head to East Legon.', 0),
      n('2', 'payment', 'You’ve been paid ₵250', 'The customer confirmed the job. The money is in your wallet.', 3),
      n('3', 'chat', 'New message from Ama', '“Please bring a spare tap.”', 26, read: true),
      n('4', 'case', 'D-JOBS replied to your case', 'We’ve looked at your report and refunded the call-out fee.', 50, read: true),
    ]}), 200, headers: {'content-type': 'application/json'}))));
    for (final dark in [false, true]) {
      DJ.setDark(dark);
      final key = GlobalKey();
      await t.pumpWidget(MultiProvider(
        providers: [Provider<DjobsApi>.value(value: api), ChangeNotifierProvider(create: (_) => NotificationsStore(api))],
        child: RepaintBoundary(key: key, child: MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(), home: const NotificationsScreen(side: 'artisan'))),
      ));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/notes${dark ? '_dark' : ''}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(b!.buffer.asUint8List());
      });
    }
    DJ.setDark(false);
  });
}
