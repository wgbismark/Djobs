import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/shell.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/providers.dart';

/// Screenshots of the artisan home (header + bottom bar), light and dark (OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('artisan home shots', (t) async {
    if (out == null) return;
    FlutterSecureStorage.setMockInitialValues({});
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() async {
      final f = File('${Platform.environment['LOCALAPPDATA']}/Pub/Cache/hosted/pub.dev/material_symbols_icons-4.2960.0/lib/fonts/MaterialSymbolsRounded.ttf');
      await (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())))).load();
    });
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(780, 1690);
    addTearDown(t.view.reset);
    for (final dark in [false, true]) {
      DJ.setDark(dark);
      final key = GlobalKey();
      await t.pumpWidget(MultiProvider(
        providers: djobsProviders(),
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            home: Builder(builder: (c) {
              final s = c.read<SessionStore>();
              s.me ??= ArtisanProfile(id: 'a1', name: 'Kofi Alokoto', email: '', verification: Verification.verified);
              return const ArtisanShell();
            }),
          ),
        ),
      ));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/home${dark ? '_dark' : ''}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(b!.buffer.asUint8List());
      });
    }
    DJ.setDark(false);
  });
}
