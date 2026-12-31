import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/core/update/push.dart';
import 'package:djobs/core/update/update_decision.dart';
import 'package:djobs/core/update/update_gate.dart';
import 'package:djobs/core/update/update_service.dart';

UpdateService _svc({
  required String installed,
  UpdateConfig? config,
  Map<String, String>? store,
  DateTime? now,
  Future<StoreInfo?> Function(String installed)? shop,
}) => UpdateService(
  installed: () async => installed,
  load: () async => config,
  prefs: UpdatePrefs.memory(store),
  now: () => now ?? DateTime(2026, 12, 30, 10),
  store: shop ?? (_) async => null,
);

void main() {
  group('decision', () {
    test('equal, newer, older, and 1.0.9 < 1.0.31', () {
      expect(decideUpdate(installed: '1.0.31', latest: '1.0.31', min: '0.0.0'), UpdateDecision.none);
      expect(decideUpdate(installed: '1.0.32', latest: '1.0.31', min: '0.0.0'), UpdateDecision.none);
      expect(decideUpdate(installed: '1.0.30', latest: '1.0.31', min: '0.0.0'), UpdateDecision.soft);
      expect(decideUpdate(installed: '1.0.9', latest: '1.0.31', min: '0.0.0'), UpdateDecision.soft);
      expect(decideUpdate(installed: '1.0.26', latest: '1.0.31', min: '1.0.27'), UpdateDecision.forced);
      expect(decideUpdate(installed: '1.0.31+33', latest: '1.0.31', min: '1.0.27'), UpdateDecision.none);
      expect(compareVersions('1.0.9', '1.0.31'), lessThan(0));
      expect(compareVersions('2.0', '1.9.9'), greaterThan(0));
    });

    test('garbage or defaults never prompt', () {
      expect(decideUpdate(installed: 'abc', latest: '9.9.9', min: '9.9.9'), UpdateDecision.none);
      expect(decideUpdate(installed: '1.0.31', latest: 'soon', min: ''), UpdateDecision.none);
      expect(decideUpdate(installed: '1.0.31', latest: '0.0.0', min: '0.0.0'), UpdateDecision.none);
      expect(decideUpdate(installed: null, latest: '9.9.9', min: '9.9.9'), UpdateDecision.none);
      expect(parseVersion('1.2.3.4'), isNull);
      expect(parseVersion('v1.2'), [1, 2, 0]);
    });
  });

  group('service', () {
    test('no Firebase answer: nothing shown (only "what\'s new" logic runs)', () async {
      final p = await _svc(installed: '1.0.31').check(usedBefore: true);
      expect(p, isNull, reason: 'no news listed for 1.0.31');
    });

    test('soft prompt shows at most once a day per version', () async {
      final store = <String, String>{};
      const c = UpdateConfig(latest: '1.0.33');
      final s = _svc(installed: '1.0.31', config: c, store: store);
      final p = await s.check(usedBefore: true);
      expect(p!.kind, PlanKind.soft);
      await s.later(p);
      expect(await s.check(usedBefore: true), isNull, reason: 'later, same day');
      final tomorrow = _svc(installed: '1.0.31', config: c, store: store, now: DateTime(2026, 12, 31, 9));
      expect((await tomorrow.check(usedBefore: true))!.kind, PlanKind.soft);
      final newer = _svc(installed: '1.0.31', config: const UpdateConfig(latest: '1.0.34'), store: store);
      expect((await newer.check(usedBefore: true))!.kind, PlanKind.soft, reason: 'a newer version asks again');
    });

    test('forced ignores "Later"', () async {
      final store = {'update_later_version': '1.0.33', 'update_later_day': '2026-12-30'};
      final p = await _svc(installed: '1.0.20', config: const UpdateConfig(latest: '1.0.33', min: '1.0.27'), store: store).check(usedBefore: true);
      expect(p!.kind, PlanKind.forced);
    });

    test('what\'s new: once after updating; not on a brand-new install', () async {
      final store = <String, String>{};
      final s = _svc(installed: '1.0.32', store: store);
      final p = await s.check(usedBefore: true);
      expect(p!.kind, PlanKind.whatsNew);
      expect(p.features, isNotEmpty);
      await s.seen(p);
      expect(await s.check(usedBefore: true), isNull);

      final fresh = <String, String>{};
      expect(await _svc(installed: '1.0.32', store: fresh).check(usedBefore: false), isNull);
      expect(fresh['whats_new_seen'], '1.0.32');
    });

    test('features from Remote Config JSON; bad JSON is ignored', () {
      expect(Feature.fromJson('[{"icon":"bell","title":"Hi","body":"x"}]').single.title, 'Hi');
      expect(Feature.fromJson('not json'), isEmpty);
      expect(Feature.fromJson('[{"icon":"bell"}]'), isEmpty);
    });

    test('automatic: the store says a newer version is live → Update available, no Firebase step', () async {
      final prefs = <String, String>{};
      Future<StoreInfo?> play(String _) async => const StoreInfo(available: true, key: 'play:40', playFlow: true);
      final s = _svc(installed: '1.0.36', store: prefs, shop: play);
      final p = await s.check(usedBefore: true);
      expect(p!.kind, PlanKind.soft);
      expect(p.playFlow, isTrue, reason: 'Update opens Google Play’s own update screen');
      expect(p.laterKey, 'play:40');
      await s.later(p);
      expect(await s.check(usedBefore: true), isNull, reason: 'Later: not again today for this version');
      final next = _svc(installed: '1.0.36', store: prefs, shop: (_) async => const StoreInfo(available: true, key: 'play:41'));
      expect((await next.check(usedBefore: true))!.kind, PlanKind.soft, reason: 'a newer one asks again');
    });

    test('automatic (iPhone): the App Store version and link are used', () async {
      final p = await _svc(
        installed: '1.0.34',
        shop: (_) async => const StoreInfo(available: true, version: '1.0.36', key: '1.0.36', url: 'https://apps.apple.com/app/id6849558369'),
      ).check(usedBefore: true);
      expect(p!.config.latest, '1.0.36');
      expect(p.config.storeUrl, 'https://apps.apple.com/app/id6849558369');
    });

    test('Firebase already says soft: the store is not asked (never two prompts)', () async {
      var asked = 0;
      final p = await _svc(
        installed: '1.0.31',
        config: const UpdateConfig(latest: '1.0.33'),
        shop: (_) async {
          asked++;
          return const StoreInfo(available: true, key: 'play:40');
        },
      ).check(usedBefore: true);
      expect(p!.config.latest, '1.0.33');
      expect(asked, 0);
    });

    test('store up to date, or it cannot tell: nothing shown; forced still comes from Firebase', () async {
      expect(await _svc(installed: '1.0.31', shop: (_) async => const StoreInfo(available: false)).check(usedBefore: true), isNull);
      expect(await _svc(installed: '1.0.31', shop: (_) async => null).check(usedBefore: true), isNull);
      final f = await _svc(installed: '1.0.20', config: const UpdateConfig(min: '1.0.27'), shop: (_) async => null).check(usedBefore: true);
      expect(f!.kind, PlanKind.forced);
    });

    test('which pushes are about an update', () {

      expect(UpdatePush.isUpdate({'type': 'app_update'}), isTrue);
      expect(UpdatePush.isUpdate({'store_url': 'https://x'}), isTrue);
      expect(UpdatePush.isUpdate({}, title: 'D-JOBS has an update'), isTrue);
      expect(UpdatePush.isUpdate({'type': 'job'}, title: 'update'), isFalse);
    });
  });

  group('screens', () {
    Future<void> show(WidgetTester t, UpdatePlan plan, {Size size = const Size(390, 844)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: UpdateLayer(plan: plan, onLater: () {}, onDone: () {}))));
      await t.pump(const Duration(seconds: 2));
    }

    const features = [Feature('bell', 'Never miss an update', 'We tell you.'), Feature('handshake', 'Choose your partner manager', '')];

    testWidgets('soft: Update and Later, the versions, the new features', (t) async {
      await show(t, const UpdatePlan(PlanKind.soft, installed: '1.0.31', config: UpdateConfig(latest: '1.0.32', message: 'New: ask for help.'), features: features));
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('New: ask for help.'), findsOneWidget);
      expect(find.text('1.0.31  →  1.0.32'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      expect(find.text('Never miss an update'), findsOneWidget);
    });

    testWidgets('forced: no Later button', (t) async {
      await show(t, const UpdatePlan(PlanKind.forced, installed: '1.0.20', config: UpdateConfig(latest: '1.0.32', min: '1.0.27')));
      expect(find.text('Please update D-JOBS'), findsOneWidget);
      expect(find.text('Update now'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
    });

    testWidgets('what\'s new: every feature and Continue; fits a small phone', (t) async {
      await show(t, UpdatePlan(PlanKind.whatsNew, installed: '1.0.32', features: whatsNew['1.0.32']!), size: const Size(320, 568));
      expect(find.text('What’s New\nin D-JOBS'), findsOneWidget);
      expect(find.text('Version 1.0.32'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
