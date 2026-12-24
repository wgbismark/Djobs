import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/widgets.dart' show IconData, Color;

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/theme/tokens.dart' show DJ;

class RegistrationDistrict {
  const RegistrationDistrict(this.code, this.name, [this.region = '']);
  final String code;
  final String name;

  /// The region it belongs to (code), when the server says.
  final String region;
}

class RegistrationCategory {
  const RegistrationCategory(this.code, this.name);
  final String code;
  final String name;
}

class RegistrationSkill {
  const RegistrationSkill(this.code, this.name, this.category);
  final String code;
  final String name;
  final String category;
}

/// One skill inside a trade (API: registration-options → trades[].skills[]).
class TradeSkill {
  const TradeSkill({
    required this.code,
    required this.name,
    this.description,
    this.popular = false,
    this.licensed = false,
    this.keywords = const [],
  });
  final String code, name;
  final String? description;
  final bool popular, licensed;
  final List<String> keywords;

  /// Name, keywords and description, for searching on the phone.
  bool matches(String q) {
    if (q.isEmpty) return true;
    final s = q.toLowerCase();
    return name.toLowerCase().contains(s) ||
        keywords.any((k) => k.toLowerCase().contains(s)) ||
        (description?.toLowerCase().contains(s) ?? false);
  }
}

/// One of the 23 trades (service groups), with its skills, popular first.
class TradeOption {
  const TradeOption(this.code, this.name, this.skills);
  final String code, name;
  final List<TradeSkill> skills;

  TradeSkill? skill(String code) =>
      skills.where((s) => s.code == code).firstOrNull;
  IconData get icon => tradeIcon(code);
  Color get color => tradeColor(code);
  Color get ink => tradeInk(code);
  Color tint([double light = .13]) => tradeTint(code, light);
}

/// The 23 service groups' names, for codes the server didn't name (never fail on a new one).
const tradeNames = {
  'plumbing': 'Plumbing & water',
  'electrical': 'Electrical & power',
  'cleaning': 'Cleaning',
  'handyman': 'Handyman',
  'tiling': 'Building & masonry',
  'cooling': 'Cooling & AC',
  'electronics': 'Electronics & appliances',
  'roofing': 'Roofing',
  'carpentry': 'Carpentry',
  'metalwork': 'Metalwork & welding',
  'painting': 'Painting',
  'household': 'Household help',
  'care': 'Care',
  'outdoor': 'Garden & outdoor',
  'pest_control': 'Pest control',
  'moving': 'Moving',
  'auto': 'Auto & mechanics',
  'fashion': 'Fashion & tailoring',
  'events': 'Events',
  'tutoring': 'Tutoring',
  'security': 'Security',
  'pets': 'Pets',
  'business': 'Business services',
};

String tradeName(String code) {
  final known = tradeNames[code];
  if (known != null) return known;
  if (code.isEmpty) return 'Other work';
  final words = code.replaceAll('_', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// Each trade's own colour, so trades are easy to tell apart.
Color tradeColor(String code) => Color(switch (code) {
  'plumbing' => 0xFF1E88E5,
  'electrical' => 0xFFF59E0B,
  'cleaning' => 0xFF14B8A6,
  'handyman' => 0xFF8D6E63,
  'tiling' => 0xFF64748B,
  'cooling' => 0xFF0EA5E9,
  'electronics' => 0xFF7C3AED,
  'roofing' => 0xFFEA580C,
  'carpentry' => 0xFFB45309,
  'metalwork' => 0xFF475569,
  'painting' => 0xFFEC4899,
  'household' => 0xFF22C55E,
  'care' => 0xFFF43F5E,
  'outdoor' => 0xFF16A34A,
  'pest_control' => 0xFF84CC16,
  'moving' => 0xFF6366F1,
  'auto' => 0xFF0F766E,
  'fashion' => 0xFFA855F7,
  'events' => 0xFFEAB308,
  'tutoring' => 0xFF4F46E5,
  'security' => 0xFF334155,
  'pets' => 0xFFF97316,
  'business' => 0xFF0D9488,
  _ => 0xFF15506C,
});

/// The trade colour for text on its tint: darker on the light theme, lighter on the dark one.
Color tradeInk(String code) => DJ.isDark
    ? Color.lerp(tradeColor(code), const Color(0xFFFFFFFF), .42)!
    : Color.lerp(tradeColor(code), const Color(0xFF0B1B24), .38)!;

/// A soft wash of the trade colour (stronger on the dark theme so it still shows).
Color tradeTint(String code, [double light = .13]) =>
    tradeColor(code).withValues(alpha: DJ.isDark ? light * 2 : light);

IconData tradeIcon(String code) => switch (code) {
  'plumbing' => Symbols.plumbing_rounded,
  'electrical' => Symbols.electrical_services_rounded,
  'cleaning' => Symbols.cleaning_services_rounded,
  'handyman' => Symbols.handyman_rounded,
  'tiling' => Symbols.foundation_rounded,
  'cooling' => Symbols.ac_unit_rounded,
  'electronics' => Symbols.devices_rounded,
  'roofing' => Symbols.roofing_rounded,
  'carpentry' => Symbols.carpenter_rounded,
  'metalwork' => Symbols.hardware_rounded,
  'painting' => Symbols.format_paint_rounded,
  'household' => Symbols.home_rounded,
  'care' => Symbols.volunteer_activism_rounded,
  'outdoor' => Symbols.yard_rounded,
  'pest_control' => Symbols.pest_control_rounded,
  'moving' => Symbols.local_shipping_rounded,
  'auto' => Symbols.directions_car_rounded,
  'fashion' => Symbols.checkroom_rounded,
  'events' => Symbols.celebration_rounded,
  'tutoring' => Symbols.school_rounded,
  'security' => Symbols.security_rounded,
  'pets' => Symbols.pets_rounded,
  'business' => Symbols.business_center_rounded,
  _ => Symbols.work_rounded,
};

class ArtisanRegistrationOptions {
  const ArtisanRegistrationOptions({
    required this.districts,
    this.regions = const [],
    required this.categories,
    required this.skills,
    required this.termsVersion,
    this.trades = const [],
    this.hasTrades = false,
  });

  final List<RegistrationDistrict> districts;

  /// Ghana's regions (API 0.34): required at registration; district is optional.
  final List<RegistrationDistrict> regions;
  final List<RegistrationCategory> categories;
  final List<RegistrationSkill> skills;
  final String termsVersion;

  /// Trades with their skills. From the server's `trades` when it has them, else built
  /// from the older categories + skills lists.
  final List<TradeOption> trades;

  /// The server speaks the trades shape (register / PATCH send `trades`).
  final bool hasTrades;

  TradeOption? trade(String code) =>
      trades.where((t) => t.code == code).firstOrNull;

  factory ArtisanRegistrationOptions.fromJson(Json json) {
    String regionOf(Json row) {
      final r = row['region'] ?? row['region_code'];
      return r is Map ? '${r['code'] ?? r['name'] ?? ''}' : '${r ?? ''}';
    }

    final districts = _rows(json, 'districts')
        .where((row) => _str(row, 'code').isNotEmpty)
        .map(
          (row) => RegistrationDistrict(
            _str(row, 'code'),
            _str(row, 'name', _str(row, 'code')),
            regionOf(row),
          ),
        )
        .toList(growable: false);
    var regions = [
      for (final r in (json['regions'] as List? ?? const []))
        if (r is Map)
          RegistrationDistrict(
            '${r['code'] ?? r['name']}',
            '${r['name'] ?? r['code']}',
          )
        else
          RegistrationDistrict('$r', '$r'),
    ];
    if (regions.isEmpty) {
      // Older servers: take the regions from the districts.
      final seen = <String>{};
      regions = [
        for (final d in districts)
          if (d.region.isNotEmpty && seen.add(d.region))
            RegistrationDistrict(d.region, d.region),
      ];
    }
    final categories = _rows(json, 'categories')
        .where((row) => _str(row, 'code').isNotEmpty)
        .map(
          (row) => RegistrationCategory(
            _str(row, 'code'),
            _str(row, 'name', tradeName(_str(row, 'code'))),
          ),
        )
        .toList(growable: false);
    final skills = _rows(json, 'skills')
        .where((row) => _str(row, 'code').isNotEmpty)
        .map(
          (row) => RegistrationSkill(
            _str(row, 'code'),
            _str(row, 'name', _str(row, 'code')),
            _str(row, 'category'),
          ),
        )
        .toList(growable: false);

    TradeSkill skillOf(Json row) => TradeSkill(
      code: _str(row, 'code'),
      name: _str(row, 'name', _str(row, 'code')),
      description: row['description'] is String
          ? row['description'] as String
          : null,
      popular: row['popular'] == true,
      licensed: row['licensed'] == true,
      keywords: [
        for (final k in (row['keywords'] as List? ?? const []))
          if (k is String) k,
      ],
    );
    List<TradeSkill> popularFirst(Iterable<TradeSkill> list) {
      final all = list.toList();
      return [...all.where((s) => s.popular), ...all.where((s) => !s.popular)];
    }

    final rawTrades = _rows(json, 'trades');
    final hasTrades = json['trades'] is List && rawTrades.isNotEmpty;
    List<TradeOption> trades;
    if (hasTrades) {
      trades = [
        for (final t in rawTrades)
          if (_str(t, 'code').isNotEmpty)
            TradeOption(
              _str(t, 'code'),
              _str(t, 'name', tradeName(_str(t, 'code'))),
              popularFirst(
                _rows(
                  t,
                  'skills',
                ).where((s) => _str(s, 'code').isNotEmpty).map(skillOf),
              ),
            ),
      ];
    } else {
      // Older servers: group the flat skills under their category.
      final rawSkills = _rows(json, 'skills');
      trades = [
        for (final c in categories)
          TradeOption(
            c.code,
            c.name,
            popularFirst(
              rawSkills
                  .where(
                    (s) =>
                        _str(s, 'category') == c.code &&
                        _str(s, 'code').isNotEmpty,
                  )
                  .map(skillOf),
            ),
          ),
      ];
    }
    return ArtisanRegistrationOptions(
      districts: districts,
      regions: regions,
      categories: categories,
      skills: skills,
      termsVersion: _str(json, 'terms_version'),
      trades: trades,
      hasTrades: hasTrades,
    );
  }
}

/// A missing or odd list is an empty list: a new server field never breaks the screen.
List<Json> _rows(Json json, String key) {
  final value = json[key];
  if (value is! List) return const [];
  return [
    for (final row in value)
      if (row is Map) Map<String, dynamic>.from(row),
  ];
}

String _str(Json json, String key, [String fallback = '']) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  if (value is num) return '$value';
  return fallback;
}
