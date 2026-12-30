import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/app.dart' show RoleChooserScreen;
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/update/update_gate.dart';
import 'package:djobs/core/update/update_service.dart';
import 'package:provider/provider.dart';

/// Screenshots of the update prompts and "What's new", light and dark (OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('update shots', (t) async {
    if (out == null) return;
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
    final plans = {
      'soft': const UpdatePlan(PlanKind.soft, installed: '1.0.31', config: UpdateConfig(latest: '1.0.32', message: 'New: choose your partner manager, ask for help, and see photos before you send them.'), features: [Feature('handshake', 'Choose your partner manager', 'By code, from a list, or none.'), Feature('support', 'Ask for help', 'Answers in the app and by SMS.')]),
      'forced': const UpdatePlan(PlanKind.forced, installed: '1.0.20', config: UpdateConfig(latest: '1.0.32', min: '1.0.27')),
      'whatsnew': UpdatePlan(PlanKind.whatsNew, installed: '1.0.32', features: whatsNew['1.0.32']!),
      'banner': const UpdatePlan(PlanKind.soft, installed: '1.0.33'),

    };
    for (final dark in [false, true]) {
      for (final e in plans.entries) {
        DJ.setDark(dark);
        final key = GlobalKey();
        await t.pumpWidget(MultiProvider(
          providers: [ChangeNotifierProvider(create: (_) => RoleStore()), ChangeNotifierProvider(create: (_) => ThemeStore())],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(),
              home: Stack(
                children: [
                  const RoleChooserScreen(),
                  if (e.key == 'banner')
                    Positioned(top: 0, left: 0, right: 0, child: PushBanner(note: const PushNote('Kofi accepted your job', 'He is on his way to East Legon. You can follow him on the map.', {'type': 'job'}), onTap: () {}, onDismiss: () {}))
                  else
                    Positioned.fill(child: UpdateLayer(plan: e.value, onLater: () {}, onDone: () {})),
                ],
              ),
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
          File('$out/${e.key}${dark ? '_dark' : ''}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
    }
    DJ.setDark(false);
  });
}
