import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';

/// For signed-in customers: how many verified artisans of each service are online near
/// their address right now, straight from the server (POST /match/suggest). No sample people.
class NearbyNow extends StatefulWidget {
  const NearbyNow({super.key, required this.lat, required this.lng, required this.onBook});
  final double lat, lng;
  final void Function(String category) onBook;

  /// Pull to refresh: ask the server again.
  static void clearCache() => _NearbyNowState._cache.clear();
  @override
  State<NearbyNow> createState() => _NearbyNowState();
}

class _NearbyNowState extends State<NearbyNow> {
  static final _cache = <String, (DateTime, Map<String, int?>)>{};
  Map<String, int?>? _counts;

  String get _key => '${widget.lat.toStringAsFixed(3)},${widget.lng.toStringAsFixed(3)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NearbyNow old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat || old.lng != widget.lng) _load();
  }

  Future<void> _load() async {
    final hit = _cache[_key];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(minutes: 5)) {
      return setState(() => _counts = hit.$2);
    }
    final api = context.read<DjobsApi>();
    final out = <String, int?>{};
    await Future.wait([
      for (final c in categories)
        api
            .suggestMatch('I need a ${c.name.toLowerCase()}', category: c.id, location: {'lat': widget.lat, 'lng': widget.lng})
            .then((r) => out[c.id] = (r['artisans_nearby'] as num?)?.toInt(), onError: (Object _) => out[c.id] = null),
    ]);
    _cache[_key] = (DateTime.now(), out);
    if (mounted) setState(() => _counts = out);
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final c = categories[i];
          final n = counts?[c.id];
          return Tap(
            onTap: () => widget.onBook(c.id),
            child: Container(
              width: 150,
              decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.liftSm()),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 56, width: double.infinity, child: SmartImage(Img.category(c.id), fallback: Container(color: DJ.sand))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13.5, weight: 750)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: counts == null
                        ? Text('Checking…', style: dj(12, color: DJ.mute))
                        : Row(
                            children: [
                              Icon(n != null && n > 0 ? Symbols.circle : Symbols.schedule_rounded, size: n != null && n > 0 ? 9 : 13, fill: 1, color: n != null && n > 0 ? DJ.green : DJ.mute),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  n == null ? 'Tap to book' : (n == 0 ? 'None online now' : '$n online near you'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: dj(12, weight: 650, color: n != null && n > 0 ? DJ.green : DJ.mute),
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
