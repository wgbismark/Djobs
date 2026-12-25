import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/shop/state/shop_store.dart';

DjobsApi _api(http.Response Function(http.Request r) answer) =>
    DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => answer(r))));

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

ShopStore _shop() => ShopStore()
  ..adopt(
    {'phone': '0244000000'},
    {
      'name': 'Real Shop',
      'category': 'plumbing',
      'status': 'active',
      'code': 'DJ-SHP-00099',
      'momo': {'network': 'mtn', 'number': '0244000000'},
      'plan': {'code': 'starter'},
      'district': {'name': 'Adentan'},
    },
    [
      {'id': 'p1', 'name': 'Pipe', 'category': 'plumbing', 'unit': 'length', 'price': 2800, 'stock': 10, 'reserved': 2},
    ],
  );

void main() {
  test('a real shop has no sample orders, payouts or numbers', () {
    final s = _shop();
    expect(s.live, isTrue);
    expect(s.orders, isEmpty);
    expect(s.payouts, isEmpty);
    expect(s.balance, 0);
    expect(s.profile.network, 'MTN MoMo');
    expect(s.products.single.price, 28);
    s.openedHome(); // the demo's simulated order never starts for a real shop
    expect(s.orders, isEmpty);
  });

  test('orders come from the server; cancelled ones are left out', () async {
    final s = _shop();
    await s.loadOrders(_api((_) => _json({
      'data': [
        {
          'ref': 'MAT-00001',
          'status': 'approved',
          'total': 5600,
          'lines': [
            {'product_id': 'p1', 'name': 'Pipe', 'unit': 'length', 'price': 2800, 'qty': 2, 'amount': 5600},
          ],
          'created_at': '2026-12-20T10:00:00Z',
        },
        {'ref': 'MAT-00002', 'status': 'cancelled', 'lines': []},
      ],
    })));
    expect(s.ordersState, Live.ready);
    expect(s.orders.single.ref, 'MAT-00001');
    expect(s.orders.single.status, MatStatus.approved);
    expect(s.orders.single.total, 56);
  });

  test('a server without shop orders says currently not available', () async {
    final s = _shop();
    await s.loadOrders(_api((_) => _json({'title': 'Not found'}, 404)));
    expect(s.ordersState, Live.unavailable);
    await s.loadEarnings(_api((_) => _json({'detail': 'Server error'}, 500)));
    expect(s.earningsState, Live.failed);
    expect(s.earningsError, 'Server error');
  });

  test('earnings come from the server in pesewas', () async {
    final s = _shop();
    await s.loadEarnings(_api((_) => _json({
      'data': {
        'balance': 9500,
        'sales': {'orders': 3, 'total': 184600},
        'payouts': [
          {'id': 'x', 'amount': 22800, 'status': 'paid', 'paid_at': '2026-12-19T09:00:00Z'},
        ],
        'schedule': 'Paid to MoMo at 09:00 and 14:00',
      },
    })));
    expect(s.earningsState, Live.ready);
    expect(s.balance, 95);
    expect(s.sales, 1846);
    expect(s.paidOrders, 3);
    expect(s.payouts.single.amount, 228);
    expect(s.payoutSchedule, 'Paid to MoMo at 09:00 and 14:00');
  });

  test('a stock change the server refuses is put back', () async {
    final s = _shop();
    final p = s.products.single;
    final err = await s.setStockLive(_api((_) => _json({'detail': 'Stock can’t go below reserved.'}, 422)), p, 11);
    expect(err, 'Stock can’t go below reserved.');
    expect(p.stock, 10);
  });

  test('a product is only saved when the server says yes', () async {
    final s = _shop();
    final draft = ShopProduct(id: '', name: 'Tap', category: 'plumbing', unit: 'piece', price: 45, stock: 3);
    final no = await s.saveLive(_api((_) => _json({'detail': 'Shop Starter lists up to 50 products.'}, 409)), draft, isNew: true);
    expect(no, 'Shop Starter lists up to 50 products.');
    expect(s.products, hasLength(1));
    String? sentPrice;
    final ok = await s.saveLive(
      _api((r) {
        sentPrice = RegExp(r'name="price"\r\n\r\n(\d+)').firstMatch(r.body)?.group(1);
        return _json({'data': {'id': 'p9', 'name': 'Tap', 'category': 'plumbing', 'unit': 'piece', 'price': 4500, 'stock': 3}}, 201);
      }),
      draft,
      isNew: true,
    );
    expect(ok, isNull);
    expect(sentPrice, '4500');
    expect(s.products.first.id, 'p9');
  });
}
