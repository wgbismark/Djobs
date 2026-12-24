import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/artisan/widgets/trade_skills_picker.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Screenshots of the trade & skills picker (run with OUT=<dir>), to check the look.
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('trade picker shots', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() async {
      final f = File('${Platform.environment['LOCALAPPDATA']}/Pub/Cache/hosted/pub.dev/material_symbols_icons-4.2960.0/lib/fonts/MaterialSymbolsRounded.ttf');
      final bytes = await f.readAsBytes();
      await (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    });
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(720, 1520);
    addTearDown(t.view.reset);

    final options = ArtisanRegistrationOptions.fromJson({
      'districts': [],
      'categories': [],
      'skills': [],
      'terms_version': '1',
      'trades': [
        for (final (code, skills) in [
          ('plumbing', ['Leak detection & repair', 'Pipe installation', 'Water tank cleaning', 'Toilet & cistern repair', 'Water heater installation', 'Borehole pump service', 'Drain unblocking', 'Plumber']),
          ('electrical', ['House wiring', 'Socket & switch repair', 'Electrician', 'Solar installation']),
          ('cleaning', ['Deep cleaning', 'Office cleaning']),
          ('handyman', ['Furniture assembly', 'Door repair']),
          ('tiling', ['Floor tiling', 'Block laying']),
          ('cooling', ['AC servicing', 'Fridge repair']),
          ('fashion', ['Tailoring', 'Beading']),
          ('auto', ['Car mechanic', 'Car wash']),
        ])
          {
            'code': code,
            'name': tradeName(code),
            'skills': [
              for (final (i, s) in skills.indexed)
                {'code': '$code$i', 'name': s, 'popular': i < 4, 'licensed': i == 4, 'description': i < 2 ? 'Find and fix the problem quickly.' : null, 'keywords': []},
            ],
          },
      ],
    });

    Future<void> shoot(String name, Widget home) async {
      final key = GlobalKey();
      await t.pumpWidget(MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(), home: RepaintBoundary(key: key, child: home)));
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

    Widget page(List<TradePick> picks) => Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Text('What work do you do?', style: dj(14, weight: 700)),
            const SizedBox(height: 8),
            TradeSkillsPicker(options: options, picks: picks, onChanged: (_) {}),
          ],
        ),
      ),
    );

    for (final dark in [false, true]) {
    DJ.setDark(dark);
    final m = dark ? 'dark' : 'light';
    await shoot('$m-1-empty', page(const []));
    await shoot('$m-2-chosen', page([TradePick('plumbing', skills: ['plumbing0', 'plumbing1', 'plumbing3'], newSkills: ['Borehole drilling']), TradePick('electrical', skills: ['electrical0'])]));
    await shoot('$m-3-chooser', TradeChooserScreen(options: options, picks: [TradePick('plumbing', skills: ['plumbing0'])]));
    await shoot('$m-4-skills', TradeSkillsScreen(trade: options.trade('plumbing')!, pick: TradePick('plumbing', skills: ['plumbing0', 'plumbing5']), isNew: false, isMain: true));
    }
    DJ.setDark(false);
  });
}
