import 'package:djobs/core/api/api_client.dart';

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

class ArtisanRegistrationOptions {
  const ArtisanRegistrationOptions({
    required this.districts,
    this.regions = const [],
    required this.categories,
    required this.skills,
    required this.termsVersion,
  });

  final List<RegistrationDistrict> districts;

  /// Ghana's regions (API 0.34): required at registration; district is optional.
  final List<RegistrationDistrict> regions;
  final List<RegistrationCategory> categories;
  final List<RegistrationSkill> skills;
  final String termsVersion;

  factory ArtisanRegistrationOptions.fromJson(Json json) {
    String regionOf(Json row) {
      final r = row['region'] ?? row['region_code'];
      return r is Map ? '${r['code'] ?? r['name'] ?? ''}' : '${r ?? ''}';
    }

    final districts = (json['districts'] is List ? _rows(json, 'districts') : const <Json>[])
        .map((row) => RegistrationDistrict(_string(row, 'code'), _string(row, 'name'), regionOf(row)))
        .toList(growable: false);
    var regions = [
      for (final r in (json['regions'] as List? ?? const []))
        if (r is Map) RegistrationDistrict('${r['code'] ?? r['name']}', '${r['name'] ?? r['code']}') else RegistrationDistrict('$r', '$r'),
    ];
    if (regions.isEmpty) {
      // Older servers: take the regions from the districts.
      final seen = <String>{};
      regions = [
        for (final d in districts)
          if (d.region.isNotEmpty && seen.add(d.region)) RegistrationDistrict(d.region, d.region),
      ];
    }
    final categories = _rows(json, 'categories')
        .map(
          (row) =>
              RegistrationCategory(_string(row, 'code'), _string(row, 'name')),
        )
        .toList(growable: false);
    final skills = _rows(json, 'skills')
        .map(
          (row) => RegistrationSkill(
            _string(row, 'code'),
            _string(row, 'name'),
            _string(row, 'category'),
          ),
        )
        .toList(growable: false);
    return ArtisanRegistrationOptions(
      districts: districts,
      regions: regions,
      categories: categories,
      skills: skills,
      termsVersion: _string(json, 'terms_version'),
    );
  }
}

List<Json> _rows(Json json, String key) {
  final value = json[key];
  if (value is! List) {
    throw FormatException('Registration options are missing $key.');
  }
  return value
      .map((row) {
        if (row is! Map) {
          throw FormatException(
            'Registration option $key contains an invalid entry.',
          );
        }
        return Map<String, dynamic>.from(row);
      })
      .toList(growable: false);
}

String _string(Json json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Registration options are missing $key.');
  }
  return value;
}
