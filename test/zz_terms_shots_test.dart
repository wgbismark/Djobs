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
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/terms_gate.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Renders the terms screen in white and dark for review (run with OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('terms screen, light and dark', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() => (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')
          ..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf')))
        .load());
    t.view.physicalSize = const Size(720, 1600);
    t.view.devicePixelRatio = 2;
    debugDisableShadows = false;
    final terms = {
      'data': {
        'role': 'artisan',
        'version': '0.3',
        'documents': ['Terms of Use', 'Privacy Policy', 'Artisan Code'],
        'languages': ['English', 'Twi', 'Ga', 'Ewe', 'Dagbani', 'Hausa'],
        'points': [
          {'icon': 'money', 'title': 'Customers pay into escrow first', 'text': 'You start only when the money is held by D-JOBS, and it is paid to you after the job is confirmed.'},
          {'icon': 'id', 'title': 'Your Ghana Card is checked', 'text': 'Two people at D-JOBS check your card and selfie before you receive jobs.'},
          {'icon': 'star', 'title': 'Ratings matter', 'text': 'Customers rate every job. Low ratings can pause your account.'},
        ],
        'checks': [],
        'accepted': false,
        'latest': null,
      },
    };
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => http.Response(jsonEncode(terms), 200, headers: {'content-type': 'application/json'}))));
    for (final dark in [false, true]) {
      DJ.setDark(dark);
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MultiProvider(
            providers: [Provider.value(value: api), ChangeNotifierProvider(create: (_) => AccountStore(api))],
            child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: TermsGate(role: 'artisan', child: const SizedBox())),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
        await t.pump(const Duration(milliseconds: 600));
      }
      for (final name in [dark ? 'dark_top' : 'light_top', dark ? 'dark_bottom' : 'light_bottom']) {
        await t.runAsync(() async {
          final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
          final b = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(b!.buffer.asUint8List());
        });
        await t.drag(find.byType(ListView), const Offset(0, -1400));
        await t.pump(const Duration(milliseconds: 600));
        // tick two boxes so both states show
        for (final l in ['I agree to the Terms of Use.', 'I am 18 or older, and the details I gave are true.']) {
          if (find.text(l).evaluate().isNotEmpty) await t.tap(find.text(l), warnIfMissed: false);
        }
        await t.pump(const Duration(milliseconds: 600));
      }
    }
    DJ.setDark(false);
    debugDisableShadows = true;
  });
}
