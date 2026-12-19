import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Services, skills, work areas and years of experience. Saved with PATCH /artisans/me and
/// in effect at once (jobs are matched on live GPS, not on these areas).
class EditWorkScreen extends StatefulWidget {
  const EditWorkScreen({super.key});
  @override
  State<EditWorkScreen> createState() => _EditWorkScreenState();
}

class _EditWorkScreenState extends State<EditWorkScreen> {
  late final _me = context.read<SessionStore>().me;
  late final Future<ArtisanRegistrationOptions> _opts = _load();
  /// Every service the artisan offers (1 to 5); a job reaches them for any of these.
  late final Set<String> _trades = {_me?.tradeCode ?? 'plumbing'};

  Future<ArtisanRegistrationOptions> _load() async {
    final api = context.read<DjobsApi>();
    final o = ArtisanRegistrationOptions.fromJson(await api.getRegistrationOptions());
    try {
      final p = (await api.getMyArtisanProfile())['artisan'] as Json?;
      final cats = [for (final c in (p?['categories'] as List? ?? const [])) '$c'];
      if (cats.isNotEmpty) _trades
        ..clear()
        ..addAll(cats);
    } on ApiException catch (_) {}
    return o;
  }
  late final Set<String> _skills = {...?_me?.skills};
  late final List<String> _areas = [...?_me?.areas];
  late int _years = _me?.years ?? 0;
  final _area = TextEditingController();
  bool _busy = false, _saved = false;
  String? _error;

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  void _addArea() {
    final a = _area.text.trim();
    if (a.length < 2 || _areas.contains(a)) return;
    setState(() {
      _areas.add(a);
      _area.clear();
    });
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().updateArtisanWork({'categories': _trades.toList(), 'skills': _skills.toList(), 'work_areas': _areas, 'years_experience': _years});
      if (!mounted) return;
      context.read<SessionStore>().updateWork(trade: _trades.first, skills: _skills.toList(), areas: _areas, years: _years);
      setState(() => _saved = true);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.fields.isEmpty ? e.message : e.fields.values.expand((v) => v).join('\n'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(title: 'My work', onBack: () => Navigator.pop(context)),
          Expanded(
            child: FutureBuilder<ArtisanRegistrationOptions>(
              future: _opts,
              builder: (context, snap) {
                if (snap.hasError) return Center(child: Text('Couldn’t load the list of services. Try again later.', style: dj(14, color: DJ.mute)));
                if (!snap.hasData) return Center(child: Spinner());
                final o = snap.data!;
                final skills = o.skills.where((s) => _trades.contains(s.category)).toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                  children: [
                    Text('Changes take effect straight away. Jobs come to you based on where you are, not these areas.', style: dj(13.5, color: DJ.mute, height: 1.45)),
                    SectionLabel('Services I offer', trailing: Text('${_trades.length} of 5', style: dj(12.5, color: DJ.mute))),
                    Text('Jobs reach you for every service you pick.', style: dj(12.5, color: DJ.mute)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in o.categories)
                          DjChip(c.name, active: _trades.contains(c.code), icon: _trades.contains(c.code) ? Symbols.check_rounded : null, onTap: () => setState(() {
                            if (_trades.contains(c.code)) {
                              if (_trades.length == 1) return; // at least one service
                              _trades.remove(c.code);
                              _skills.removeWhere((k) => o.skills.any((s) => s.code == k && s.category == c.code));
                            } else if (_trades.length < 5) {
                              _trades.add(c.code);
                            }
                          })),
                      ],
                    ),
                    SectionLabel('Skills', trailing: Text('${_skills.length} of 5 chosen', style: dj(12.5, color: _skills.length >= 5 ? DJ.gold : DJ.mute))),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in skills)
                          DjChip(s.name, active: _skills.contains(s.code), icon: _skills.contains(s.code) ? Symbols.check_rounded : null, onTap: () => setState(() => _skills.contains(s.code) ? _skills.remove(s.code) : (_skills.length < 5 ? _skills.add(s.code) : null))),
                      ],
                    ),
                    SectionLabel('Areas you like to work in'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in _areas)
                          Tap(
                            onTap: () => setState(() => _areas.remove(a)),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                              decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(20)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(a, style: dj(13, weight: 650, color: DJ.teal)), const SizedBox(width: 4), Icon(Symbols.close_rounded, size: 15, color: DJ.teal)]),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: DjInput(controller: _area, hint: 'Add an area, e.g. Madina', onSubmitted: (_) => _addArea())),
                        const SizedBox(width: 8),
                        IconBtn(Symbols.add_rounded, bg: DJ.tealSoft, color: DJ.teal, onTap: _addArea),
                      ],
                    ),
                    SectionLabel('Years of experience'),
                    Row(
                      children: [
                        IconBtn(Symbols.remove_rounded, onTap: _years > 0 ? () => setState(() => _years--) : null),
                        SizedBox(width: 64, child: Center(child: Roll(child: Text('$_years', key: ValueKey(_years), style: djDisplay(28))))),
                        IconBtn(Symbols.add_rounded, onTap: _years < 60 ? () => setState(() => _years++) : null),
                        const SizedBox(width: 8),
                        Text(_years == 1 ? 'year' : 'years', style: dj(15, weight: 650)),
                      ],
                    ),
                    if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: dj(13.5, color: DJ.red))),
                  ],
                );
              },
            ),
          ),
          FooterBar(
            child: DjButton(_saved ? 'Saved' : 'Save changes', icon: _saved ? Symbols.check_rounded : null, loading: _busy, onPressed: _busy || _saved || _skills.isEmpty ? null : _save),
          ),
        ],
      ),
    ),
  );
}
