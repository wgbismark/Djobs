import 'package:djobs/core/api/api_client.dart';

/// One trade the artisan does, with its skills (API: `trades[]` on register / PATCH).
/// [skills] are codes from that trade's list (or pending ones to keep); [newSkills] are
/// typed names that wait for approval. The first pick is the main trade.
class TradePick {
  TradePick(this.trade, {List<String>? skills, List<String>? newSkills})
    : skills = [...?skills],
      newSkills = [...?newSkills];

  final String trade;
  final List<String> skills;
  final List<String> newSkills;

  int get count => skills.length + newSkills.length;
  bool get valid => count > 0;

  TradePick copy() => TradePick(trade, skills: skills, newSkills: newSkills);

  Json toJson() => {
    'trade': trade,
    if (skills.isNotEmpty) 'skills': [...skills],
    if (newSkills.isNotEmpty) 'new_skills': [...newSkills],
  };

  static const maxTrades = 5;
  static const maxNewSkills = 3;
}

/// The older flat shape, for servers that have no `trades` yet.
Json legacyWorkFields(List<TradePick> picks) => {
  'categories': [for (final p in picks) p.trade],
  'skills': [
    for (final p in picks) ...p.skills,
  ],
  'new_skills': [
    for (final p in picks)
      for (final n in p.newSkills) {'name': n, 'category': p.trade},
  ],
};
