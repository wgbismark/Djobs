import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/estimates/live_artisan_profile_screen.dart';

/// Real artisans, with their faces: everyone who sent this customer an estimate or
/// worked for them. The API lets a customer open exactly those profiles
/// (GET /artisans/{id}/profile); there is no public list of all artisans yet.
class RealArtisans extends StatefulWidget {
  const RealArtisans({super.key});

  /// Pull to refresh: ask the server again.
  static void clearCache() => _RealArtisansState._at = null;
  @override
  State<RealArtisans> createState() => _RealArtisansState();
}

class _RealArtisansState extends State<RealArtisans> {
  static List<Json>? _cache;
  static DateTime? _at;
  List<Json>? _people = _cache;

  @override
  void initState() {
    super.initState();
    if (_at == null || DateTime.now().difference(_at!) > const Duration(minutes: 5)) _load();
  }

  Future<void> _load() async {
    final api = context.read<DjobsApi>();
    try {
      final jobs = ((await api.listMyJobs())['data'] as List? ?? const []).whereType<Json>().toList();
      final ids = <String>{};
      // Who worked for them…
      for (final j in jobs) {
        if (j['artisan_id'] != null) ids.add('${j['artisan_id']}');
      }
      // …and who priced their open requests.
      await Future.wait([
        for (final j in jobs.where((j) => j['status'] == 'open'))
          api.listEstimates('${j['id']}').then<void>((r) {
            for (final e in (r['data'] as List? ?? const []).whereType<Json>()) {
              final id = (e['artisan'] as Json?)?['id'];
              if (id != null) ids.add('$id');
            }
          }, onError: (Object _) {}),
      ]);
      final people = <Json>[];
      await Future.wait([
        for (final id in ids.take(12))
          api.getArtisanProfile(id).then<void>((r) {
            final p = (r['data'] as Json?) ?? r;
            people.add({...p, 'id': p['id'] ?? id});
            final photo = p['photo_url'] as String?;
            if (photo != null) livePhotos['live:$id'] = photo;
          }, onError: (Object _) {}),
      ]);
      // Best rated first; new artisans after.
      people.sort((a, b) => ((b['rating'] as num?) ?? 0).compareTo((a['rating'] as num?) ?? 0));
      _cache = people;
      _at = DateTime.now();
      if (mounted) setState(() => _people = people);
    } on ApiException {
      if (mounted) setState(() => _people ??= const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    if (people == null || people.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
          child: Row(
            children: [
              Expanded(child: Text('Your artisans', style: dj(20, weight: 800))),
              Text('Verified', style: dj(13, weight: 700, color: DJ.teal)),
            ],
          ),
        ),
        SizedBox(
          height: 228,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => Rise(index: i, child: _Card(p: people[i])),
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.p});
  final Json p;
  @override
  Widget build(BuildContext context) {
    final id = '${p['id']}';
    final name = '${p['name'] ?? 'Artisan'}';
    final photo = p['photo_url'] as String?;
    final rating = (p['rating'] as num?)?.toDouble();
    final jobs = (p['jobs_count'] as num?)?.toInt() ?? 0;
    final services = [
      for (final s in (p['services'] as List? ?? const []))
        s is Map ? '${s['name'] ?? categoryById('${s['code']}').name}' : categoryById('$s').name,
    ];
    final initials = name.split(' ').where((s) => s.isNotEmpty).map((s) => s[0]).take(2).join();
    final fallback = Container(
      color: DJ.brandTeal,
      alignment: Alignment.center,
      child: Text(initials, style: dj(40, weight: 800, color: Colors.white)),
    );
    return Tap(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveArtisanProfileScreen(artisanKey: 'live:$id'))),
      child: Container(
        width: 150,
        decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.hairline()),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 140,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (photo != null)
                    Image.network(photo, fit: BoxFit.cover, alignment: const Alignment(0, -.4), errorBuilder: (_, _, _) => fallback)
                  else
                    fallback,
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.star_rounded, size: 13, fill: 1, color: DJ.gold),
                          const SizedBox(width: 2),
                          Text(rating == null || rating == 0 ? 'New' : rating.toStringAsFixed(1), style: dj(11.5, weight: 800, color: const Color(0xFF111113))),
                        ],
                      ),
                    ),
                  ),
                  if (p['verified'] != false) Positioned(right: 8, top: 8, child: Icon(Symbols.verified_rounded, size: 22, fill: 1, color: DJ.gold)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14.5, weight: 750)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
              child: Text(
                [if (services.isNotEmpty) services.first, if (jobs > 0) '$jobs job${jobs == 1 ? '' : 's'}'].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: dj(12, color: DJ.mute),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
