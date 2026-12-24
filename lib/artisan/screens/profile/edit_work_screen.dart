import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/widgets/trade_skills_picker.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;

/// Trades with their skills, work areas and years of experience. Saved with
/// PATCH /artisans/me and in effect at once.
class EditWorkScreen extends StatefulWidget {
  const EditWorkScreen({super.key});
  @override
  State<EditWorkScreen> createState() => _EditWorkScreenState();
}

class _EditWorkScreenState extends State<EditWorkScreen> {
  late final _me = context.read<SessionStore>().me;
  ArtisanRegistrationOptions? _options;
  List<TradePick> _picks = [];
  List<TradePick> _start = [];
  final Map<String, String> _names = {};
  final Set<String> _pendingCodes = {};
  late final List<String> _areas = [...?_me?.areas];
  late final List<String> _startAreas = [...?_me?.areas];
  late int _years = _me?.years ?? 0;
  late final int _startYears = _me?.years ?? 0;
  final _area = TextEditingController();
  bool _loading = true, _busy = false, _saved = false, _tried = false;
  String? _error, _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  void _adoptTrades(List<ArtisanTrade> trades) {
    _names.clear();
    _pendingCodes.clear();
    for (final t in trades) {
      for (final s in t.skills) {
        if (s.code.isEmpty) continue;
        _names[s.code] = s.name;
        if (s.pending) _pendingCodes.add(s.code);
      }
    }
    _picks = [
      for (final t in trades)
        if (t.toPick().valid) t.toPick(),
    ];
    _start = [for (final p in _picks) p.copy()];
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final api = context.read<DjobsApi>();
    final session = context.read<SessionStore>();
    try {
      final o = ArtisanRegistrationOptions.fromJson(
        await api.getRegistrationOptions(),
      );
      try {
        final p = (await api.getMyArtisanProfile())['artisan'];
        if (p is Map) {
          session.updateFromServerProfile(Map<String, dynamic>.from(p));
        }
      } on ApiException {
        // Use what the phone already has.
      }
      if (!mounted) return;
      setState(() {
        _options = o;
        _adoptTrades(session.me?.trades ?? const []);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.detailForUi;
          _loading = false;
        });
      }
    }
  }

  bool get _changed {
    String key(List<TradePick> l) =>
        l.map((p) => '${p.trade}:${p.skills.join(',')}|${p.newSkills.join(',')}').join(';');
    return key(_picks) != key(_start) ||
        _years != _startYears ||
        _areas.join('|') != _startAreas.join('|');
  }

  void _addArea() {
    final a = _area.text.trim();
    if (a.length < 2 ||
        _areas.length >= 10 ||
        _areas.any((x) => x.toLowerCase() == a.toLowerCase())) {
      return;
    }
    setState(() {
      _areas.add(a);
      _area.clear();
    });
  }

  Future<void> _save() async {
    if (_picks.isEmpty) {
      setState(() => _tried = true);
      return;
    }
    final options = _options!;
    final useTrades = options.hasTrades || (_me?.tradesShape ?? false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await context.read<DjobsApi>().updateArtisanWork({
        if (useTrades)
          'trades': [for (final p in _picks) p.toJson()]
        else ...{
          'categories': legacyWorkFields(_picks)['categories'],
          'skills': legacyWorkFields(_picks)['skills'],
        },
        'work_areas': _areas,
        'years_experience': _years,
      });
      if (!mounted) return;
      final session = context.read<SessionStore>();
      final p = r['artisan'];
      if (p is Map) {
        session.updateFromServerProfile(Map<String, dynamic>.from(p));
      } else {
        session.updateWork(
          trade: _picks.first.trade,
          skills: [for (final p in _picks) ...p.skills],
          areas: _areas,
          years: _years,
        );
      }
      setState(() => _saved = true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.fields.isEmpty
              ? e.detailForUi
              : e.fields.values.expand((v) => v).join('\n'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    final count = _picks.fold(0, (n, p) => n + p.count);
    final waiting = _picks.fold(
      0,
      (n, p) =>
          n + p.newSkills.length + p.skills.where(_pendingCodes.contains).length,
    );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  TopBar(
                    title: 'My services & skills',
                    sub: options == null
                        ? null
                        : '${_picks.length} service${_picks.length == 1 ? '' : 's'} · $count skill${count == 1 ? '' : 's'}',
                    onBack: _busy ? null : () => Navigator.pop(context),
                  ),
                  Expanded(child: _body(options, waiting)),
                  if (options != null)
                    FooterBar(
                      child: DjButton(
                        _saved
                            ? 'Saved'
                            : _picks.isEmpty
                            ? 'Add at least one service'
                            : 'Save changes',
                        icon: _saved ? Symbols.check_rounded : null,
                        loading: _busy,
                        onPressed: _busy || _saved || !_changed || _picks.isEmpty
                            ? null
                            : _save,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(ArtisanRegistrationOptions? options, int waiting) {
    if (_loading) return Center(child: Spinner());
    if (options == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.cloud_off_rounded, size: 40, color: DJ.faint),
              const SizedBox(height: 10),
              Text(
                _loadError ?? 'Couldn’t load the list of services.',
                textAlign: TextAlign.center,
                style: dj(14, color: DJ.mute),
              ),
              const SizedBox(height: 14),
              DjButton(
                'Try again',
                icon: Symbols.refresh_rounded,
                expand: false,
                onPressed: _load,
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: DJ.teal,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
        children: [
          Text(
            'Changes take effect straight away. Jobs reach you for every service you do.',
            style: dj(13.5, color: DJ.mute, height: 1.45),
          ),
          if (waiting > 0) ...[
            const SizedBox(height: 12),
            Reveal(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: DJ.goldSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Symbols.hourglass_top_rounded, color: DJ.goldInk),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        waiting == 1
                            ? '1 skill is waiting for approval by your partner manager.'
                            : '$waiting skills are waiting for approval by your partner manager.',
                        style: dj(13, color: DJ.goldInk, height: 1.4, weight: 650),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          SectionLabel('What work do you do?', top: 20),
          TradeSkillsPicker(
            options: options,
            picks: _picks,
            skillNames: _names,
            pendingCodes: _pendingCodes,
            showErrors: _tried,
            onChanged: (next) => setState(() {
              _picks = next;
              _saved = false;
            }),
          ),
          SectionLabel('Areas you like to work in'),
          if (_areas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in _areas)
                    Tap(
                      onTap: () => setState(() => _areas.remove(a)),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                        decoration: BoxDecoration(
                          color: DJ.tealSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(a, style: dj(13, weight: 650, color: DJ.teal)),
                            const SizedBox(width: 4),
                            Icon(Symbols.close_rounded, size: 15, color: DJ.teal),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: DjInput(
                  controller: _area,
                  hint: 'Add an area, e.g. Madina',
                  onSubmitted: (_) => _addArea(),
                ),
              ),
              const SizedBox(width: 8),
              IconBtn(
                Symbols.add_rounded,
                bg: DJ.tealSoft,
                color: DJ.teal,
                onTap: _areas.length < 10 ? _addArea : null,
              ),
            ],
          ),
          SectionLabel('Years of experience'),
          Row(
            children: [
              IconBtn(
                Symbols.remove_rounded,
                onTap: _years > 0 ? () => setState(() => _years--) : null,
              ),
              SizedBox(
                width: 64,
                child: Center(
                  child: Roll(
                    child: Text(
                      '$_years',
                      key: ValueKey(_years),
                      style: djDisplay(28),
                    ),
                  ),
                ),
              ),
              IconBtn(
                Symbols.add_rounded,
                onTap: _years < 60 ? () => setState(() => _years++) : null,
              ),
              const SizedBox(width: 8),
              Text(_years == 1 ? 'year' : 'years', style: dj(15, weight: 650)),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: ErrorBanner(_error!),
            ),
        ],
      ),
    );
  }
}
