import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/artisan/widgets/trade_skills_picker.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/theme.dart';

class _Api extends Fake implements DjobsApi {
  @override
  Future<Json> skillMatches(String name, {String? category}) async => {'data': []};
}

/// "Other skill" while typing with the keyboard open (run with OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('other skill with keyboard', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(720, 1520);
    addTearDown(t.view.reset);
    final options = ArtisanRegistrationOptions.fromJson({
      'districts': [], 'categories': [], 'skills': [], 'terms_version': '1',
      'trades': [
        {
          'code': 'plumbing',
          'name': 'Plumbing',
          'skills': [
            for (final (i, s) in ['Leak repair', 'Pipe installation', 'Water tank cleaning', 'Toilet repair', 'Water heater installation', 'Borehole pump service', 'Drain unblocking', 'Pump repair'].indexed)
              {'code': 'p$i', 'name': s, 'popular': i < 4, 'keywords': []},
          ],
        },
      ],
    });
    final key = GlobalKey();
    await t.pumpWidget(Provider<DjobsApi>.value(
      value: _Api(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: RepaintBoundary(key: key, child: TradeSkillsScreen(trade: options.trade('plumbing')!, pick: TradePick('plumbing', skills: ['p0']), isNew: false, isMain: true)),
      ),
    ));
    await t.pump(const Duration(seconds: 2));
    await t.scrollUntilVisible(find.text('e.g. Borehole pump repair'), 200, scrollable: find.byType(Scrollable).first);
    final field = find.ancestor(of: find.text('e.g. Borehole pump repair'), matching: find.byType(TextField));
    await t.ensureVisible(field);
    await t.tap(field);
    t.view.viewInsets = const FakeViewPadding(bottom: 560); // keyboard
    await t.pump(const Duration(milliseconds: 500));
    t.testTextInput.enterText('pump');
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Did you mean?'), findsOneWidget);
    await t.runAsync(() async {
      final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
      final b = await im.toByteData(format: ui.ImageByteFormat.png);
      File('$out/other_skill.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(b!.buffer.asUint8List());
    });
  });
}
