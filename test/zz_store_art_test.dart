import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';

/// Google Play art: the 512×512 icon and the 1024×500 feature graphic (run with OUT=<dir>).
void main() {
  final out = Platform.environment['OUT'];
  testWidgets('play store art', (t) async {
    if (out == null) return;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    t.view.devicePixelRatio = 1;
    DJ.setDark(false);

    Future<void> shoot(String name, Size size, Widget child) async {
      t.view.physicalSize = size;
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: RepaintBoundary(key: key, child: Material(type: MaterialType.transparency, child: SizedBox.fromSize(size: size, child: child))),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
        await t.pump(const Duration(milliseconds: 300));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    const navy = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF15506C), Color(0xFF0E3242), Color(0xFF0A2430)]);

    // 512×512 icon: the D-JOBS mark on brand navy (Play rounds the corners itself).
    await shoot(
      'icon-512',
      const Size(512, 512),
      DecoratedBox(
        decoration: const BoxDecoration(gradient: navy),
        child: Center(child: DjMark(size: 330, fg: DJ.cream)),
      ),
    );

    // 1024×500 feature graphic.
    final photo = AssetImage(Img.welcomeHero);
    await t.runAsync(() => precacheImage(photo, t.element(find.byType(MaterialApp))));
    await shoot(
      'feature-1024x500',
      const Size(1024, 500),
      DecoratedBox(
        decoration: const BoxDecoration(gradient: navy),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 520,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .55]).createShader(r),
                child: Image(image: photo, fit: BoxFit.cover, alignment: const Alignment(0, -.2)),
              ),
            ),
            Positioned(
              left: 64,
              top: 0,
              bottom: 0,
              width: 560,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [DjMark(size: 64, fg: DJ.cream), const SizedBox(width: 16), DjWordmark(size: 38, fg: DJ.cream)]),
                  const SizedBox(height: 34),
                  Text('Verified artisans.\nPaid safely.', style: djDisplay(58, color: Colors.white, height: 1.02)),
                  const SizedBox(height: 18),
                  Text('Plumbers, electricians, carpenters and more across Ghana. MoMo escrow on every job.',
                      style: dj(21, color: Colors.white.withValues(alpha: .82), height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  });
}
