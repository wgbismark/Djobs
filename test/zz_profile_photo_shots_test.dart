import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/profile/profile_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/providers.dart';

/// Profile picture crop, old (top) vs new (faceCrop), and the Profile page,
/// light and dark (OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('profile photo shots', (t) async {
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

    Future<void> shot(String name, Widget child) async {
      final key = GlobalKey();
      await t.pumpWidget(MultiProvider(
        providers: djobsProviders(),
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(), home: child),
        ),
      ));
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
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

    final tall = Platform.environment['TALL'];
    Widget pic(String file, Alignment a, {bool circle = true}) => ClipRRect(
      borderRadius: BorderRadius.circular(circle ? 40 : 8),
      child: Image(
        image: file.startsWith('tall_') ? FileImage(File('$tall/$file')) : AssetImage('assets/images/people/$file'),
        width: circle ? 80 : 64,
        height: circle ? 80 : 78,
        fit: BoxFit.cover,
        alignment: a,
      ),
    );

    DJ.setDark(false);
    await shot('crop_compare', Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, a) in [('Old: from the top', Alignment.topCenter), ('New: faceCrop', faceCrop)]) ...[
                Text(label, style: dj(16, weight: 800)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final f in ['efo.jpg', 'customer.jpg', 'abena.jpg', 'kwame.jpg']) pic(f, a),
                  for (final f in ['efo.jpg', 'customer.jpg']) pic(f, a, circle: false),
                  if (tall != null)
                    for (final f in ['tall_efo.jpg', 'tall_customer.jpg']) ...[pic(f, a), pic(f, a, circle: false)],
                ]),
                const SizedBox(height: 22),
              ],
            ],
          ),
        ),
      ),
    ));

    for (final dark in [false, true]) {
      DJ.setDark(dark);
      await shot('profile${dark ? '_dark' : ''}', Builder(builder: (c) {
        final s = c.read<SessionStore>();
        s.me ??= ArtisanProfile(id: 'efo', name: 'Efo Mensah', email: '', verification: Verification.verified);
        return const ProfileScreen(asTab: true);
      }));
    }
    DJ.setDark(false);
  });
}
