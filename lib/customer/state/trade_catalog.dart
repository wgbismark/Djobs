import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/rules.dart' show serverSkillNames;

/// The services (trades) and their skills that customers book from
/// (GET /artisans/registration-options → trades[].skills). Kept for the session.
class TradeCatalog {
  static ArtisanRegistrationOptions? _cached;
  static Future<ArtisanRegistrationOptions?>? _loading;

  static ArtisanRegistrationOptions? get cached => _cached;

  static Future<ArtisanRegistrationOptions?> load(
    DjobsApi? api, {
    bool refresh = false,
  }) {
    if (!refresh && _cached != null) return Future.value(_cached);
    if (!refresh && _loading != null) return _loading!;
    final f = _fetch(api);
    _loading = f;
    return f.whenComplete(() => _loading = null);
  }

  static Future<ArtisanRegistrationOptions?> _fetch(DjobsApi? api) async {
    if (api == null) return null;
    try {
      final o = ArtisanRegistrationOptions.fromJson(
        await api.getRegistrationOptions(),
      );
      if (o.trades.isEmpty) return null;
      for (final t in o.trades) {
        for (final s in t.skills) {
          serverSkillNames[s.code] = s.name;
        }
      }
      return _cached = o;
    } on ApiException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Offline or signed out: the services on the phone, without skills.
  static List<TradeOption> fallback() => [
    for (final c in categories) TradeOption(c.id, c.name, const []),
  ];
}

/// The skill to suggest when the customer isn't sure (e.g. "Plumber").
TradeSkill? generalSkill(TradeOption t) {
  if (t.skills.isEmpty) return null;
  bool general(TradeSkill s) {
    final n = s.name.toLowerCase();
    final c = s.code.toLowerCase();
    return c == t.code ||
        c.startsWith('general') ||
        c.endsWith('_general') ||
        n.startsWith('general') ||
        s.keywords.any((k) => k.toLowerCase() == 'general');
  }

  return t.skills.where(general).firstOrNull ??
      t.skills
          .where((s) => !s.name.contains(' ') && !s.name.contains('&'))
          .firstOrNull;
}
