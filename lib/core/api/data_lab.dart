import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Read-only look at what the staging server holds for the signed-in account:
/// bookings, cases, options, and how many artisans each part of town has.
class DataLabScreen extends StatefulWidget {
  const DataLabScreen({super.key});
  @override
  State<DataLabScreen> createState() => _DataLabScreenState();
}

class _Item {
  _Item(this.title, this.call);
  final String title;
  final Future<Json> Function(DjobsApi) call;
  Object? data;
  String? error;
  bool open = false;
}

const _spots = {
  'East Legon': (5.6355, -0.1610),
  'Osu': (5.5560, -0.1820),
  'Madina': (5.6830, -0.1650),
  'Spintex': (5.6280, -0.1100),
  'Adenta': (5.7070, -0.1560),
  'Kasoa': (5.5340, -0.4170),
  'Tema': (5.6698, -0.0166),
  'Kumasi': (6.6885, -1.6244),
};

class _DataLabScreenState extends State<DataLabScreen> {
  late final DjobsApi _api = context.read<DjobsApi>();
  bool _busy = false;

  late final _items = [
    _Item('My account', (a) => a.getMe()),
    _Item('My bookings', (a) => a.listMyJobs()),
    _Item('My problem reports', (a) => a.listMyCases()),
    _Item('Artisan sign-up options (districts, services, skills)', (a) => a.getRegistrationOptions()),
    _Item('Plans', (a) => a.getPlans()),
    for (final s in _spots.entries)
      _Item(
        'Artisans near ${s.key}',
        (a) => a.suggestMatch('My kitchen tap is leaking', category: 'plumbing', location: {'lat': s.value.$1, 'lng': s.value.$2}),
      ),
    _Item('Artisans near East Legon (electrical)', (a) => a.suggestMatch('No light in my bedroom, sockets dead', category: 'electrical', location: {'lat': 5.6355, 'lng': -0.1610})),
    _Item('Market shops', (a) => a.listMarketShops()),
    _Item('My artisan profile', (a) => a.getMyArtisanProfile()),
    _Item('My shop', (a) => a.getMyShop()),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    for (final it in _items) {
      it
        ..data = null
        ..error = null;
    }
    await Future.wait([
      for (final it in _items)
        () async {
          try {
            final r = await it.call(_api);
            it.data = r;
          } on ApiException catch (e) {
            it.error = '${e.status}: ${e.message}';
          } catch (e) {
            it.error = '$e';
          }
          _log(it);
          if (mounted) setState(() {});
        }(),
    ]);
    if (mounted) setState(() => _busy = false);
  }

  /// Also written to the device log (tag DJDATA) so it can be read over adb.
  void _log(_Item it) {
    final text = it.error ?? const JsonEncoder.withIndent(' ').convert(it.data);
    debugPrint('DJDATA ### ${it.title}');
    for (final line in text.split('\n')) {
      for (var i = 0; i < line.length; i += 800) {
        debugPrint('DJDATA ${line.substring(i, (i + 800).clamp(0, line.length))}');
      }
    }
  }

  static String _summary(Object? d) {
    if (d is! Map) return '';
    if (d['artisans_nearby'] != null || d.containsKey('artisans_nearby')) {
      final n = d['artisans_nearby'];
      final skills = (d['skills'] as List? ?? const []).length;
      return n == null ? 'No count returned · $skills skills' : '$n artisans nearby · $skills skills';
    }
    final data = d['data'];
    if (data is List) return '${data.length} item${data.length == 1 ? '' : 's'}';
    if (data is Map) return '${data.length} fields';
    return '${d.length} fields';
  }

  @override
  Widget build(BuildContext context) {
    final done = _items.where((i) => i.data != null || i.error != null).length;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'What’s on the server', sub: Uri.parse(apiUrl).host, onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                children: [
                  Text(_busy ? 'Reading… $done of ${_items.length}' : 'Read ${_items.length} lists', style: djDisplay(28)),
                  const SizedBox(height: 6),
                  Text('Only reads. Tap a row to see exactly what came back.', style: dj(14, color: DJ.mute)),
                  const SizedBox(height: 16),
                  for (final (i, it) in _items.indexed)
                    Reveal(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DjCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Tap(
                                onTap: () => setState(() => it.open = !it.open),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Icon(
                                        it.error != null
                                            ? Symbols.info_rounded
                                            : it.data != null
                                            ? Symbols.check_circle_rounded
                                            : Symbols.hourglass_top_rounded,
                                        fill: 1,
                                        color: it.error != null ? DJ.goldDeep : (it.data != null ? DJ.teal : DJ.faint),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(it.title, style: dj(14.5, weight: 700)),
                                            Text(it.error ?? _summary(it.data), style: dj(12.5, color: DJ.mute)),
                                          ],
                                        ),
                                      ),
                                      AnimatedRotation(
                                        turns: it.open ? .5 : 0,
                                        duration: const Duration(milliseconds: 220),
                                        child: Icon(Symbols.expand_more_rounded, color: DJ.mute),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                child: it.open && it.data != null
                                    ? Container(
                                        width: double.infinity,
                                        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(12)),
                                        child: SelectableText(
                                          const JsonEncoder.withIndent('  ').convert(it.data),
                                          style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5, color: DJ.navy, height: 1.4),
                                        ),
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            FooterBar(child: DjButton('Read again', icon: Symbols.refresh_rounded, loading: _busy, onPressed: _load)),
          ],
        ),
      ),
    );
  }
}
