import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/app.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/providers.dart';

/// Every side must fit a small phone with big text, and a tablet, without overflowing.
void main() {
  setUpAll(() async {
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load();
    }
    await (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf'))).load();
  });

  final out = Platform.environment['OUT'];
  const screens = {
    'small_bigtext': (Size(640, 1136), 2.0, 1.3), // 320 x 568, text at 130%
    'tablet': (Size(2560, 1600), 2.0, 1.0), // 1280 x 800 landscape
  };
  for (final e in screens.entries) {
    for (final role in [null, AppRole.customer, AppRole.artisan, AppRole.shop]) {
      testWidgets('${e.key}: ${role?.name ?? 'chooser'} fits', (t) async {
        t.view.physicalSize = e.value.$1;
        t.view.devicePixelRatio = e.value.$2;
        t.platformDispatcher.textScaleFactorTestValue = e.value.$3;
        addTearDown(() {
          t.view.reset();
          t.platformDispatcher.clearTextScaleFactorTestValue();
        });
        final key = GlobalKey();
        await t.pumpWidget(RepaintBoundary(key: key, child: MultiProvider(providers: djobsProviders(), child: const DjobsApp())));
        await t.pump(const Duration(seconds: 2));
        if (role != null) t.element(find.byType(DjobsApp)).read<RoleStore>().set(role);
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(t.takeException(), isNull);
        if (out != null) {
          await t.runAsync(() async {
            final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: .5);
            File('$out/${e.key}_${role?.name ?? 'chooser'}.png').writeAsBytesSync((await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
          });
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 7));
      });
    }
  }
}
