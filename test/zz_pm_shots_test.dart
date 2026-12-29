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

import 'package:djobs/app.dart' show RoleChooserScreen;
import 'package:djobs/artisan/models/artisan_reference.dart';
import 'package:djobs/artisan/screens/profile/help_requests_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/widgets/partner_manager_picker.dart';
import 'package:djobs/artisan/widgets/reference_status.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Screenshots of the partner manager step, help requests, reference banner and the
/// chooser, light and dark (run with OUT=<dir>), to check the look.
final _pms = [
  {'pm_account_id': 'p1', 'name': 'Kofi Mensah', 'business_name': 'Mensah Works', 'account_code': 'GA-ADE-0001-6', 'district': {'code': 'GA-ADE', 'name': 'Adentan'}, 'area': 'Adentan Housing Down, near the market', 'distance_m': 420},
  {'pm_account_id': 'p2', 'name': 'Ama Owusu', 'business_name': 'Owusu Artisan Hub', 'account_code': 'GA-LEK-0012-3', 'district': {'code': 'GA-LEK', 'name': 'La Nkwantanang Madina'}, 'area': 'Madina Zongo Junction', 'distance_m': 2350},
  {'pm_account_id': 'p3', 'name': 'Yaw Boateng', 'business_name': '', 'account_code': 'GA-ACC-0003-9', 'district': {'code': 'GA-ACC', 'name': 'Accra Metro'}, 'area': 'Kokomlemle, Accra', 'distance_m': 11800},
];

DjobsApi _api() => DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
  http.Response j(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json'});
  final p = r.url.path;
  if (p.endsWith('/partner-managers/nearby')) {
    final q = (jsonDecode(r.body) as Map)['search'];
    return j({'data': q == 'zzz' ? [] : _pms});
  }
  if (p.endsWith('/artisans/partner-code')) {
    final code = (jsonDecode(r.body) as Map)['partner_code'];
    if (code == 'GA-XXX-9999-9') return j({'title': 'Invalid', 'detail': 'invalid', 'errors': {'partner_code': ['We can’t find a partner manager with this code. Check it and try again.']}}, 422);
    return j({'data': {'name': 'Kofi Mensah', 'business_name': 'Mensah Works', 'district': {'name': 'Adentan'}}});
  }
  if (p.endsWith('/help-requests')) {
    return j({
      'data': {
        'help_requests': [
          {'id': 'h2', 'status': 'open', 'message': 'A customer wants me to come back tomorrow for extra tiling. Do I send a new estimate?', 'created_at': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(), 'due_at': DateTime.now().add(const Duration(hours: 45)).toIso8601String(), 'overdue': false},
          {'id': 'h1', 'status': 'answered', 'message': 'How do I withdraw my money to MoMo?', 'created_at': '2026-12-20T09:12:00Z', 'answer': 'Open Earnings, tap Withdraw to MoMo and choose the amount. It reaches you in minutes.', 'answered_at': '2026-12-20T15:40:00Z'},
        ],
        'transfer': {'status': 'active', 'supported_by': 'Owusu Artisan Hub'},
      },
    });
  }
  return j({'title': 'Not found', 'detail': 'Not found'}, 404);
})));

void main() {
  final out = Platform.environment['OUT'];
  testWidgets('partner manager shots', (t) async {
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
    final api = _api();

    Future<void> shoot(String name, Widget home, {bool dark = false, Future<void> Function()? act}) async {
      DJ.setDark(dark);
      final key = GlobalKey();
      final session = SessionStore()..me = ArtisanProfile(id: 'a1', name: 'Kwame Mensah', email: '', verification: Verification.verified);
      session.me!.reference = ArtisanReference.parse({'required': true, 'after_jobs': 5, 'jobs_done': 5, 'reference': null});
      await t.pumpWidget(MultiProvider(
        providers: [
          Provider<DjobsApi>.value(value: api),
          ChangeNotifierProvider<SessionStore>.value(value: session),
          ChangeNotifierProvider<RoleStore>(create: (_) => RoleStore()),
          ChangeNotifierProvider<ThemeStore>(create: (_) => ThemeStore()),
        ],
        child: MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: buildTheme(), home: RepaintBoundary(key: key, child: home)),
      ));
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
        await t.pump(const Duration(milliseconds: 400));
      }
      if (act != null) await act();
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name${dark ? '_dark' : ''}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    Widget step(PartnerChoice c, {bool missing = false}) => Scaffold(
      body: SafeArea(
        child: StatefulBuilder(
          builder: (context, set) => ListView(
            padding: const EdgeInsets.all(18),
            children: [PartnerManagerStep(choice: c, lat: 5.66, lng: -.16, showMissing: missing, onChanged: (n) => set(() => c = n))],
          ),
        ),
      ),
    );

    for (final dark in [false, true]) {
      await shoot('1_chooser', const RoleChooserScreen(), dark: dark);
      await shoot('2_unset_missing', step(const PartnerChoice(), missing: true), dark: dark);
      await shoot('3_code_typing', step(const PartnerChoice(mode: PartnerMode.code)), dark: dark, act: () async {
        await t.enterText(find.byType(TextField), 'gaade0');
      });
      await shoot('4_code_ok', step(const PartnerChoice(mode: PartnerMode.code)), dark: dark, act: () async {
        await t.enterText(find.byType(TextField), 'GAADE00016');
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 600)));
        await t.pump(const Duration(milliseconds: 500));
      });
      await shoot('5_code_bad', step(const PartnerChoice(mode: PartnerMode.code)), dark: dark, act: () async {
        await t.enterText(find.byType(TextField), 'GAXXX99999');
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 600)));
        await t.pump(const Duration(milliseconds: 500));
      });
      await shoot('6_list_chosen', step(PartnerChoice(mode: PartnerMode.list, chosen: _pms[1])), dark: dark);
      await shoot('7_list_empty', step(const PartnerChoice(mode: PartnerMode.list)), dark: dark, act: () async {
        await t.enterText(find.byType(TextField), 'zzz');
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 700)));
        await t.pump(const Duration(milliseconds: 500));
      });
      await shoot('8_none', step(const PartnerChoice(mode: PartnerMode.none)), dark: dark);
      await shoot('9_help', const HelpRequestsScreen(managerName: 'Mensah Works'), dark: dark);
      await shoot('10_reference_support', const Scaffold(body: SafeArea(child: Column(children: [SizedBox(height: 20), ReferenceStatus(load: false)]))), dark: dark);
    }
    DJ.setDark(false);
  });
}
