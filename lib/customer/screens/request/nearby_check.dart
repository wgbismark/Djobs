import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/theme/tokens.dart';

/// Asks the server (POST /match/suggest) how many artisans could take this job near the address,
/// so the customer knows before sending whether anyone will see it.
class NearbyCheck extends StatefulWidget {
  const NearbyCheck({super.key, required this.text, required this.category, required this.lat, required this.lng});
  final String text, category;
  final double lat, lng;
  @override
  State<NearbyCheck> createState() => _NearbyCheckState();
}

class _NearbyCheckState extends State<NearbyCheck> {
  int? _count;
  bool _loading = true;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(NearbyCheck old) {
    super.didUpdateWidget(old);
    if (old.category != widget.category || old.lat != widget.lat || old.lng != widget.lng || old.text != widget.text) {
      _wait?.cancel();
      _wait = Timer(const Duration(milliseconds: 700), _ask);
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Future<void> _ask() async {
    final text = widget.text.trim().length >= 3 ? widget.text.trim() : categoryById(widget.category).name;
    try {
      final r = await context.read<DjobsApi>().suggestMatch(text, category: widget.category, location: {'lat': widget.lat, 'lng': widget.lng});
      if (mounted) setState(() { _count = (r['artisans_nearby'] as num?)?.toInt(); _loading = false; });
    } on ApiException {
      if (mounted) setState(() { _count = null; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _count == null) return const SizedBox.shrink();
    final n = _count!, none = n == 0;
    final trade = categoryById(widget.category).name.toLowerCase();
    final color = none ? DJ.gold : DJ.teal;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: .3))),
      child: Row(
        children: [
          Icon(none ? Symbols.person_search_rounded : Symbols.groups_rounded, color: color, fill: 1, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              none
                  ? 'No $trade artisan is online near this address right now. You can still send it: it reaches them when they come online.'
                  : '$n verified $trade artisan${n == 1 ? '' : 's'} near this address can see your request.',
              style: dj(13.5, height: 1.4, weight: 600),
            ),
          ),
        ],
      ),
    );
  }
}
