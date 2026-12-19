import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/app.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/providers.dart';
import 'package:djobs/shop/state/shop_store.dart';

void main() {
  // Real fonts, so layouts are measured as on a phone.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load();
    }
  });

  Future<void> phone(WidgetTester t) async {
    // The connected phone: 720 x 1600 at 2x.
    t.view.physicalSize = const Size(720, 1600);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(providers: djobsProviders(), child: const DjobsApp()));
    await t.pump(const Duration(seconds: 2));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the chooser offers all three sides', (t) async {
    await phone(t);
    for (final s in ['I need a job done', 'I’m an artisan', 'I own a shop']) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('demo shop: sign in and visit every screen', (t) async {
    await phone(t);
    await t.tap(find.text('I own a shop'));
    await settle(t);
    await t.tap(find.text('Sign in to my shop'));
    await settle(t);
    expect(find.textContaining('phone number?'), findsOneWidget);
    await t.tap(find.textContaining('Look around the demo shop', findRichText: true));
    await settle(t);
    expect(find.text('MAT-00057', findRichText: true), findsNothing); // ref sits beside its age
    expect(find.textContaining('MAT-00057'), findsOneWidget);

    await t.tap(find.textContaining('MAT-00057'));
    await settle(t);
    await t.tap(find.text('Basin mixer tap · chrome'));
    await settle(t);
    expect(find.text('1 of 2 packed'), findsOneWidget);
    Navigator.of(t.element(find.text('1 of 2 packed'))).pop();
    await settle(t);

    await t.tap(find.text('Products'));
    await settle(t);
    await t.tap(find.text('Kitchen sink waste trap').first);
    await settle(t);
    expect(find.text('Edit product'), findsOneWidget);
    Navigator.of(t.element(find.text('Edit product'))).pop();
    await settle(t);
    await t.tap(find.text('Earnings'));
    await settle(t);
    expect(find.text('Ready to be paid'), findsOneWidget);
    await t.tap(find.text('Shop'));
    await settle(t);
    expect(find.text('DJ-SHP-00014'), findsOneWidget);
    t.element(find.byType(DjobsApp)).read<ShopStore>().signOut();
    await settle(t);
  });

  testWidgets('new shop: apply, get verified, start selling', (t) async {
    await phone(t);
    final c = t.element(find.byType(DjobsApp));
    c.read<RoleStore>().set(AppRole.shop);
    await settle(t);
    c.read<ShopStore>().signIn('0201234567');
    await settle(t);
    await t.enterText(find.byType(TextField).at(0), 'Madina Pipes');
    await t.dragUntilVisible(find.text('Where is it?'), find.byType(ListView), const Offset(0, -300));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Zongo Junction');
    await t.pump();
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.enterText(find.byType(TextField).at(0), 'BN-1234');
    await t.enterText(find.byType(TextField).at(1), 'GHA-123456789-0');
    for (final d in ['Business registration', 'Owner’s Ghana Card', 'Photo of your shopfront']) {
      await t.ensureVisible(find.text(d).last);
      await t.tap(find.text(d).last);
      await settle(t);
    }
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.tap(find.text('Send my application'));
    await settle(t);
    await t.tap(find.text('Demo: pass the first check'));
    await settle(t);
    await t.tap(find.text('Demo: pass the second check'));
    await settle(t);
    expect(find.text('Add your first product'), findsOneWidget);
    c.read<ShopStore>().signOut();
    await t.pump(const Duration(seconds: 5));
  });

  test('CSV is all or nothing', () {
    final s = ShopStore()..signIn(ShopStore.demoPhone);
    expect(s.parseCsv('name,category,price,stock,unit\nTap,plumbing,20,5,piece').rows.single.price, 20);
    expect(s.parseCsv('Tap,plumbing,20,5,piece\nBad,plumbing,free,5,piece').errors, hasLength(1));
    expect(s.parseCsv('"Tap, brass",plumbing,20,5,piece').rows.single.name, 'Tap, brass');
    expect(s.parseCsv('Tap,plumbing,NaN,5,piece').errors, hasLength(1));
    s.dispose();
  });

  test('payouts leave at 09:00 and 14:00', () {
    final s = ShopStore();
    expect(s.nextPayout(DateTime.utc(2026, 12, 11, 8)).hour, 9);
    expect(s.nextPayout(DateTime.utc(2026, 12, 11, 9)).hour, 14);
    expect(s.nextPayout(DateTime.utc(2026, 12, 31, 15)), DateTime.utc(2027, 1, 1, 9));
  });

  test('a linked order reserves stock, then pays the shop once', () {
    final s = ShopStore()..signIn(ShopStore.demoPhone);
    final p = s.products.firstWhere((p) => p.id == 'p2');
    final stock = p.stock, reserved = p.reserved, money = s.balance;
    final m = Materials(estId: 'EST-4200', items: const [], total: 90, status: MatStatus.approved);
    List<OrderLine> lines(Materials _) => [OrderLine('p2', 'Trap', 'piece', 45, 2)];
    s.syncArtisan(m, lines);
    expect(p.reserved, reserved + 2);
    m.status = MatStatus.paid;
    s.syncArtisan(m, lines);
    s.syncArtisan(m, lines);
    expect((p.stock, p.reserved, s.balance), (stock - 2, reserved, money + 90));
    s.dispose();
  });

  test('artisan pay: no tax per job, one open case per job', () {
    final w = WorkStore();
    final p = w.payouts.first;
    expect(p.net, p.labour - p.commission + p.materials);
    w.dispose();
    final cs = CaseStore();
    final a = cs.open(CaseSide.customer, 'J1', CaseType.dispute, 'x' * 10);
    expect(cs.open(CaseSide.customer, 'J1', CaseType.quality, 'y' * 10), same(a));
    expect(cs.held(CaseSide.customer, 'J1'), isTrue);
    cs.resolve(a);
    expect(cs.held(CaseSide.customer, 'J1'), isFalse);
    cs.dispose();
  });
}
