import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';

/// Shop categories (API ShopCategory).
const shopCategories = <String, (String, IconData)>{
  'plumbing': ('Plumbing', Symbols.plumbing_rounded),
  'electrical': ('Electrical', Symbols.electrical_services_rounded),
  'building': ('Building', Symbols.foundation_rounded),
  'painting': ('Painting', Symbols.format_paint_rounded),
  'cleaning': ('Cleaning', Symbols.cleaning_services_rounded),
  'hardware': ('Hardware', Symbols.hardware_rounded),
};

enum ShopPlan { starter, pro }

extension ShopPlanInfo on ShopPlan {
  String get label => this == ShopPlan.starter ? 'Shop Starter' : 'Shop Pro';
  int get fee => this == ShopPlan.starter ? planShopStarter : planShopPro;
  int? get limit => this == ShopPlan.starter ? 50 : null;
  List<String> get benefits => this == ShopPlan.starter
      ? const ['List up to 50 products', 'Orders from verified artisans', 'Paid to MoMo twice a day']
      : const ['Unlimited products', 'Everything in Shop Starter', 'Room for your whole shop'];
}

/// Where the shop is on its way to selling.
enum ShopStage { signedOut, applying, submitted, checked, active }

class ShopProfile {
  String name, category, district, address, regNo, ghanaCard, network, momo;
  ShopPlan plan;
  ShopPlan? nextPlan;
  String? code;
  ShopProfile({
    this.name = '',
    this.category = 'plumbing',
    this.district = 'Adentan',
    this.address = '',
    this.regNo = '',
    this.ghanaCard = '',
    this.network = 'MTN MoMo',
    this.momo = '',
    this.plan = ShopPlan.starter,
    this.code,
  });
}

class ShopProduct {
  final String id;
  String name, category, unit, description;
  double price;
  int stock, reserved;
  bool active;
  ShopProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.unit,
    required this.price,
    required this.stock,
    this.reserved = 0,
    this.description = '',
    this.active = true,
  });
  int get available => stock - reserved;
  bool get out => available <= 0;
  bool get low => available <= 5;
}

class OrderLine {
  final String productId, name, unit;
  final double price;
  final int qty;
  bool packed = false;
  OrderLine(this.productId, this.name, this.unit, this.price, this.qty);
  double get amount => price * qty;
}

class ShopOrder {
  final String ref;
  final List<OrderLine> lines;
  final DateTime at;
  MatStatus status;
  double total;
  String? note, invoiceNo;
  bool linked; // follows a live job on the artisan side of this app
  ShopOrder(this.ref, this.lines, this.at, this.status, {this.note, this.invoiceNo, this.linked = false}) : total = lines.fold(0, (s, l) => s + l.amount);
  bool get open => status != MatStatus.paid;
  bool get toPack => status == MatStatus.estimate || status == MatStatus.approved;
  double get discount => r2(lines.fold<double>(0, (s, l) => s + l.amount) - total).clamp(0, double.infinity);
  int get packedCount => lines.where((l) => l.packed).length;
}

/// A shop sees an order once the customer approves it.
(String, String, IconData) orderState(MatStatus s) => switch (s) {
  MatStatus.estimate || MatStatus.approved => ('Reserved', 'Put the items aside. An artisan is coming to buy them.', Symbols.inventory_2_rounded),
  MatStatus.variance => ('Price check', 'The till was above the approved price. The customer is deciding.', Symbols.price_change_rounded),
  MatStatus.purchased => ('Collected', 'The artisan has the goods and is taking them to the job.', Symbols.local_shipping_rounded),
  MatStatus.delivered => ('Delivered', 'On site. The artisan is checking the items.', Symbols.home_pin_rounded),
  MatStatus.confirmed => ('Payment due', 'Goods confirmed. The customer is paying now.', Symbols.hourglass_top_rounded),
  MatStatus.paid => ('Paid', 'The money is in your wallet.', Symbols.check_circle_rounded),
  MatStatus.held => ('On hold', 'The shop code on the invoice did not match. D-JOBS is checking.', Symbols.gpp_maybe_rounded),
};

class ShopPayout {
  final double amount;
  final DateTime at;
  const ShopPayout(this.amount, this.at);
}

class ShopNotice {
  final String title, body;
  final DateTime at = DateTime.now();
  ShopNotice(this.title, this.body);
}

/// One CSV upload: either every row is good, or nothing is published.
class CsvResult {
  final List<ShopProduct> rows;
  final List<String> errors;
  const CsvResult(this.rows, this.errors);
}

/// The shop side. Mirrors the API's /shops/me endpoints; everything marked SIM
/// stands in for the backend.
class ShopStore extends ChangeNotifier {
  final _timers = <Timer>[];
  final notice = ValueNotifier<ShopNotice?>(null);
  final inbox = <ShopNotice>[];

  ShopStage stage = ShopStage.signedOut;
  ShopProfile profile = ShopProfile();
  final products = <ShopProduct>[];
  final orders = <ShopOrder>[];
  final payouts = <ShopPayout>[];
  double balance = 0, sales = 0;
  int paidOrders = 0, _seq = 100;
  bool _simOrderSent = false;

  bool get active => stage == ShopStage.active;
  List<ShopOrder> get openOrders => orders.where((o) => o.open).toList();
  List<ShopOrder> get doneOrders => orders.where((o) => !o.open).toList();
  List<ShopProduct> get lowStock => products.where((p) => p.active && p.low).toList();
  int get listed => products.where((p) => p.active).length;
  bool get full => profile.plan.limit != null && listed >= profile.plan.limit!;

  /// Payouts leave at 09:00 and 14:00 (Accra time).
  DateTime nextPayout([DateTime? from]) {
    final n = (from ?? DateTime.now()).toUtc();
    for (final h in const [9, 14]) {
      final t = DateTime.utc(n.year, n.month, n.day, h);
      if (t.isAfter(n)) return t;
    }
    return DateTime.utc(n.year, n.month, n.day + 1, 9);
  }

  // ───── sign-in ─────
  static const demoPhone = '0244112233', demoCode = '123456';

  /// The demo number opens a shop that is already selling; any other starts an application.
  void signIn(String phone) {
    if (phone.replaceAll(RegExp(r'\D'), '') == demoPhone) {
      _loadDemo();
    } else {
      profile = ShopProfile(momo: phone);
      stage = ShopStage.applying;
    }
    notifyListeners();
  }

  /// Called on sign-out, to end the server sign-in too.
  VoidCallback? onSignOut;

  /// Signed in by the D-JOBS server. [shop] is GET /shops/me (null before applying).
  void adopt(Map<String, dynamic> user, Map<String, dynamic>? shop, List<dynamic> items) {
    _clear();
    products.clear();
    orders.clear();
    if (shop == null) {
      profile = ShopProfile(momo: (user['phone'] as String?) ?? '');
      stage = ShopStage.applying;
      return notifyListeners();
    }
    final plan = shop['plan'] as Map?, momo = shop['momo'] as Map?, district = shop['district'] as Map?;
    profile = ShopProfile(
      name: '${shop['name']}',
      category: shopCategories.containsKey(shop['category']) ? shop['category'] as String : 'hardware',
      district: '${district?['name'] ?? ''}',
      address: '${shop['address'] ?? ''}',
      regNo: '${shop['business_reg_no'] ?? ''}',
      momo: '${momo?['number'] ?? ''}',
      plan: plan?['code'] == 'pro' ? ShopPlan.pro : ShopPlan.starter,
      code: shop['code'] as String?,
    );
    stage = switch (shop['status']) {
      'active' => ShopStage.active,
      _ => shop['verification'] == 'maker_approved' ? ShopStage.checked : ShopStage.submitted,
    };
    for (final raw in items) {
      final p = raw as Map;
      products.add(ShopProduct(
        id: '${p['id']}',
        name: '${p['name']}',
        category: shopCategories.containsKey(p['category']) ? p['category'] as String : 'hardware',
        unit: '${p['unit']}',
        price: ((p['price'] as num?) ?? 0) / 100,
        stock: (p['stock'] as num?)?.toInt() ?? 0,
        reserved: (p['reserved'] as num?)?.toInt() ?? 0,
        description: '${p['description'] ?? ''}',
        active: p['active'] != false,
      ));
    }
    notifyListeners();
  }

  void signOut() {
    onSignOut?.call();
    _clear();
    stage = ShopStage.signedOut;
    profile = ShopProfile();
    products.clear();
    orders.clear();
    payouts.clear();
    inbox.clear();
    balance = sales = 0;
    paidOrders = 0;
    _simOrderSent = false;
    notifyListeners();
  }

  // ───── verification ─────
  void submit() {
    stage = ShopStage.submitted;
    notifyListeners();
  }

  /// SIM: one staff member approves, then a different one confirms.
  void simApprove() {
    if (stage == ShopStage.submitted) {
      stage = ShopStage.checked;
    } else if (stage == ShopStage.checked) {
      stage = ShopStage.active;
      profile.code = 'DJ-SHP-00052';
      _say('You’re verified', 'Your shop code is ${profile.code}. Add your first products.');
    }
    notifyListeners();
  }

  // ───── catalogue ─────
  /// Null when saved, or why not.
  String? saveProduct(ShopProduct p) {
    final isNew = !products.any((x) => x.id == p.id);
    if (isNew && p.active && full) return 'Shop Starter lists up to 50 products. Hide one or move to Shop Pro.';
    if (isNew) products.insert(0, p);
    notifyListeners();
    return null;
  }

  String newId() => 'sp${_seq++}';

  String? setActive(ShopProduct p, bool v) {
    if (v && !p.active && full) return 'Shop Starter lists up to 50 products. Hide one or move to Shop Pro.';
    p.active = v;
    notifyListeners();
    return null;
  }

  void setStock(ShopProduct p, int v) {
    p.stock = v < p.reserved ? p.reserved : v;
    notifyListeners();
  }

  /// Columns: name,category,price,stock,unit,description (price in cedis).
  CsvResult parseCsv(String text) {
    final rows = <ShopProduct>[], errors = <String>[];
    final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    if (lines.isNotEmpty && lines.first.toLowerCase().replaceAll(' ', '').startsWith('name,category')) lines.removeAt(0);
    if (lines.isEmpty) return CsvResult(rows, ['Add at least one product row.']);
    for (final (i, line) in lines.indexed) {
      final c = _cells(line);
      final n = 'Row ${i + 1}';
      if (c.length < 5) {
        errors.add('$n: needs name, category, price, stock and unit.');
        continue;
      }
      final price = double.tryParse(c[2]), stock = int.tryParse(c[3]), cat = c[1].toLowerCase();
      if (c[0].isEmpty) {
        errors.add('$n: the name is missing.');
      } else if (!shopCategories.containsKey(cat)) {
        errors.add('$n: “${c[1]}” isn’t a category. Use ${shopCategories.keys.join(', ')}.');
      } else if (price == null || !price.isFinite || price <= 0) {
        errors.add('$n: the price must be a number above 0.');
      } else if (stock == null || stock < 0) {
        errors.add('$n: the stock must be a whole number.');
      } else if (c[4].isEmpty) {
        errors.add('$n: the unit is missing.');
      } else {
        rows.add(ShopProduct(id: newId(), name: c[0], category: cat, price: r2(price), stock: stock, unit: c[4], description: c.length > 5 ? c.sublist(5).join(', ') : ''));
      }
    }
    final limit = profile.plan.limit;
    if (limit != null && listed + rows.length > limit) errors.add('Shop Starter lists up to $limit products. You have room for ${limit - listed}.');
    return CsvResult(rows, errors);
  }

  /// Splits one CSV line, honouring "quoted, cells".
  List<String> _cells(String line) {
    final out = <String>[];
    var cur = StringBuffer(), quoted = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (quoted && i + 1 < line.length && line[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (ch == ',' && !quoted) {
        out.add(cur.toString().trim());
        cur = StringBuffer();
      } else {
        cur.write(ch);
      }
    }
    out.add(cur.toString().trim());
    return out;
  }

  void publish(List<ShopProduct> rows) {
    products.insertAll(0, rows);
    notifyListeners();
  }

  // ───── plan ─────
  /// Shops change plan from their next month.
  void changePlan(ShopPlan? p) {
    profile.nextPlan = p == profile.plan ? null : p;
    notifyListeners();
  }

  // ───── orders ─────
  void togglePacked(OrderLine l) {
    l.packed = !l.packed;
    notifyListeners();
  }

  void _reserve(ShopOrder o, int sign) {
    for (final l in o.lines) {
      for (final p in products.where((p) => p.id == l.productId)) {
        p.reserved += sign * l.qty;
      }
    }
  }

  void _arrive(ShopOrder o) {
    orders.insert(0, o);
    _reserve(o, 1);
    _say('New order ${o.ref}', '${o.lines.length} item${o.lines.length == 1 ? '' : 's'} · ${ghs(o.total)}. Stock is reserved.');
  }

  void _move(ShopOrder o, MatStatus s) {
    if (o.status == s || o.status == MatStatus.paid) return;
    o.status = s;
    switch (s) {
      case MatStatus.purchased:
        o.invoiceNo ??= 'INV-${o.ref.substring(4)}';
        _say('${o.ref} collected', 'The artisan has the goods.');
      case MatStatus.held:
        _say('${o.ref} is on hold', 'The shop code didn’t match. D-JOBS is checking.');
      case MatStatus.paid:
        _reserve(o, -1);
        for (final l in o.lines) {
          for (final p in products.where((p) => p.id == l.productId)) {
            p.stock = (p.stock - l.qty).clamp(0, 1 << 30);
          }
        }
        balance += o.total;
        sales += o.total;
        paidOrders++;
        _say('Paid ${ghs(o.total)}', '${o.ref} is in your wallet.');
      default:
        break;
    }
  }

  /// When the materials on the artisan side of this app come from this shop,
  /// the order shows up here and follows the job.
  void syncArtisan(Materials? m, List<OrderLine> Function(Materials) linesOf) {
    if (!active || profile.code != demoShopCode || m == null || m.status == MatStatus.estimate) return;
    final ref = 'MAT-${m.estId.split('-').last}';
    final i = orders.indexWhere((o) => o.ref == ref);
    if (i < 0) {
      final lines = linesOf(m);
      if (lines.isEmpty) return;
      _arrive(ShopOrder(ref, lines, DateTime.now(), MatStatus.approved, linked: true));
      orders.first.total = m.total;
    }
    final o = orders.firstWhere((o) => o.ref == ref);
    o.total = m.total;
    _move(o, m.status);
    notifyListeners();
  }

  void openedHome() {
    if (_simOrderSent || profile.code != demoShopCode) return;
    _simOrderSent = true;
    // SIM: a new order comes in and travels all the way to paid.
    _after(7000, () {
      final o = ShopOrder('MAT-00058', [_line('p2', 2), _line('p5', 1)], DateTime.now(), MatStatus.approved, note: 'Coming before noon.');
      _arrive(o);
      for (final (ms, s) in const [(22000, MatStatus.purchased), (34000, MatStatus.delivered), (42000, MatStatus.confirmed), (52000, MatStatus.paid)]) {
        _after(ms, () => _move(o, s));
      }
    });
  }

  OrderLine _line(String id, int qty) {
    final p = products.firstWhere((p) => p.id == id);
    return OrderLine(id, p.name, p.unit, p.price, qty);
  }

  // ───── helpers ─────
  void _say(String t, String b) {
    final n = ShopNotice(t, b);
    inbox.insert(0, n);
    notice.value = n;
  }

  void _after(int ms, VoidCallback f) => _timers.add(
    Timer(Duration(milliseconds: ms), () {
      f();
      notifyListeners();
    }),
  );

  void _clear() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  /// The sample shop's registry code.
  static const demoShopCode = 'DJ-SHP-00014';

  void _loadDemo() {
    stage = ShopStage.active;
    profile = ShopProfile(
      name: 'Abossey Okai Plumbing Supplies',
      address: 'Spare Parts Road, Abossey Okai',
      district: 'Accra Metropolitan',
      regNo: 'BN-204417-2021',
      momo: '024 411 2233',
      code: demoShopCode,
    );
    // Same ids and prices as the artisan market, so linked orders match.
    products.addAll([
      ShopProduct(id: 'p2', name: 'Kitchen sink waste trap', category: 'plumbing', unit: 'piece', price: 45, stock: 24),
      ShopProduct(id: 'p1', name: 'PVC pipe ½" · 3 m', category: 'plumbing', unit: 'length', price: 28, stock: 60),
      ShopProduct(id: 'p5', name: 'PVC solvent cement · 250 ml', category: 'plumbing', unit: 'tin', price: 30, stock: 4),
      ShopProduct(id: 's1', name: 'Basin mixer tap · chrome', category: 'plumbing', unit: 'piece', price: 185, stock: 9),
      ShopProduct(id: 's2', name: 'Ball valve ¾"', category: 'plumbing', unit: 'piece', price: 38, stock: 31),
      ShopProduct(id: 's3', name: 'Toilet cistern repair kit', category: 'plumbing', unit: 'kit', price: 95, stock: 2),
      ShopProduct(id: 's4', name: 'Polytank float valve', category: 'plumbing', unit: 'piece', price: 55, stock: 0),
      ShopProduct(id: 's5', name: 'Pipe wrench · 14 inch', category: 'hardware', unit: 'piece', price: 120, stock: 7, active: false),
    ]);
    final now = DateTime.now();
    orders.addAll([
      ShopOrder('MAT-00057', [_line('s1', 1), _line('s2', 2)], now.subtract(const Duration(minutes: 24)), MatStatus.approved, note: 'Please keep the chrome one.'),
      ShopOrder('MAT-00055', [_line('p1', 4), _line('p2', 1)], now.subtract(const Duration(hours: 3)), MatStatus.delivered, invoiceNo: 'INV-00055'),
      ShopOrder('MAT-00049', [_line('s3', 1)], now.subtract(const Duration(days: 1)), MatStatus.paid, invoiceNo: 'INV-00049'),
      ShopOrder('MAT-00044', [_line('p1', 6), _line('p5', 2)], now.subtract(const Duration(days: 2)), MatStatus.paid, invoiceNo: 'INV-00044'),
    ]);
    for (final o in openOrders) {
      _reserve(o, 1);
    }
    balance = 95;
    sales = 1846;
    paidOrders = 17;
    payouts.addAll([
      ShopPayout(228, now.subtract(const Duration(days: 1))),
      ShopPayout(412.5, now.subtract(const Duration(days: 3))),
      ShopPayout(640, now.subtract(const Duration(days: 5))),
    ]);
  }
}
