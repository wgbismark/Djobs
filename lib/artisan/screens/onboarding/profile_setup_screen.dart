import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/artisan/widgets/skill_picker.dart';
import 'package:djobs/core/widgets/ui.dart';

const trades = [
  ('Plumber', 'plumbing', Symbols.plumbing_rounded),
  ('Electrician', 'electrical', Symbols.electrical_services_rounded),
  ('Cleaner', 'cleaning', Symbols.cleaning_services_rounded),
  ('Handyman', 'handyman', Symbols.handyman_rounded),
  ('Mason & tiler', 'tiling', Symbols.grid_view_rounded),
];

/// Onboarding step 1/2 — trade, skills (incl. artisan-suggested), areas, experience.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  /// Every service the artisan offers, in the order picked (1 to 5).
  final Set<String> _trades = {};
  String get _tradeCode => _trades.isEmpty ? '' : _trades.first;
  String _districtCode = '', _regionCode = '';
  final Set<String> _skills = {};
  final List<String> _pending = [];
  final Set<String> _areas = {};
  final _areaController = TextEditingController();
  final _districtSearch = TextEditingController();
  /// Their name as on the Ghana Card (sent as full_name when they register).
  late final _name = TextEditingController(text: _startName(context.read<SessionStore>().me?.name ?? ''));
  static String _startName(String n) => const ['D-JOBS artisan', 'Artisan', 'D-JOBS customer'].contains(n.trim()) ? '' : n;
  bool get _nameOk => _name.text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length >= 2;
  int _years = 3;
  ArtisanRegistrationOptions? _options;
  bool _loading = true;
  String? _error;

  bool get _ok =>
      _options != null &&
      _nameOk &&
      _tradeCode.isNotEmpty &&
      (_options!.regions.isEmpty ? _districtCode.isNotEmpty : _regionCode.isNotEmpty) &&
      _skills.length + _pending.length >= 1;

  @override
  void dispose() {
    _areaController.dispose();
    _districtSearch.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<DjobsApi>();
      final response = await api.getRegistrationOptions();
      final options = ArtisanRegistrationOptions.fromJson(response);
      if (options.categories.isEmpty || (options.districts.isEmpty && options.regions.isEmpty)) {
        throw const FormatException(
          'No artisan categories or regions are available yet.',
        );
      }
      if (!mounted) return;
      setState(() {
        _options = options;
        final me = context.read<SessionStore>().me;
        final before = me?.tradeCodes ?? const <String>[];
        _trades
          ..clear()
          ..addAll(before.isNotEmpty ? before : [options.categories.first.code]);
        _districtCode = before.isNotEmpty ? me!.districtCode : '';
        _regionCode = before.isNotEmpty ? me!.regionCode : '';
        if (before.isNotEmpty) {
          _skills
            ..clear()
            ..addAll(me!.skills);
          _pending
            ..clear()
            ..addAll(me.pendingSkills);
          _areas
            ..clear()
            ..addAll(me.areas.where((a) => !options.districts.any((d) => d.name == a || d.code == a)));
          _years = me.years;
        }
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  String _categoryLabel(RegistrationCategory category) =>
      trades.where((trade) => trade.$2 == category.code).firstOrNull?.$1 ??
      category.name;

  IconData _categoryIcon(String code) => switch (code) {
    'plumbing' => Symbols.plumbing_rounded,
    'electrical' => Symbols.electrical_services_rounded,
    'cleaning' => Symbols.cleaning_services_rounded,
    'handyman' => Symbols.handyman_rounded,
    'tiling' => Symbols.grid_view_rounded,
    _ => Symbols.work_rounded,
  };

  void _addArea() {
    final area = _areaController.text.trim();
    if (area.isEmpty ||
        _areas.length >= 10 ||
        _areas.any((value) => value.toLowerCase() == area.toLowerCase())) {
      return;
    }
    setState(() {
      _areas.add(area);
      _areaController.clear();
    });
  }

  Future<void> _chooseDistrict(List<RegistrationDistrict> districts) async {
    _districtSearch.clear();
    final result = await showDjSheet<String>(
      context,
      scroll: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = _districtSearch.text.trim().toLowerCase();
          final matches = districts.where((district) {
            if (_regionCode.isNotEmpty &&
                district.region.isNotEmpty &&
                district.region != _regionCode) {
              return false;
            }
            return query.isEmpty ||
                district.name.toLowerCase().contains(query) ||
                district.code.toLowerCase().contains(query);
          }).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Choose your district', style: djDisplay(20, weight: 800)),
              const SizedBox(height: 10),
              DjInput(
                controller: _districtSearch,
                hint: 'Search district',
                prefixIcon: Symbols.search_rounded,
                onChanged: (_) => setSheetState(() {}),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final district in matches)
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 4),
                        title: Text(
                          district.name,
                          style: dj(15, weight: 650),
                        ),
                        subtitle: Text(
                          district.code,
                          style: dj(12, color: DJ.mute),
                        ),
                        trailing: _districtCode == district.code
                            ? Icon(
                                Symbols.check_circle_rounded,
                                color: DJ.teal,
                                fill: 1,
                              )
                            : null,
                        onTap: () =>
                            Navigator.pop(sheetContext, district.code),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() => _districtCode = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me!;
    final options = _options;
    final category = options?.categories
        .where((c) => c.code == _tradeCode)
        .firstOrNull;
    final pickerCategories = [
      for (final c in options?.categories ?? const <RegistrationCategory>[])
        if (_trades.contains(c.code)) ServiceCategory(c.code, c.name, _categoryIcon(c.code), ''),
    ];
    final availableSkills = options?.skills
        .where((skill) => _trades.contains(skill.category))
        .map((skill) => Skill(skill.code, skill.name, skill.category, const []))
        .toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Your profile',
              sub: 'Step 1 of 2',
              trailing: Tap(
                onTap: () => unawaited(context.read<SessionStore>().signOut()),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'Sign out',
                    style: dj(14, weight: 700, color: DJ.mute),
                  ),
                ),
              ),
            ),
            _Progress(step: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                children: [
                  Text('Akwaaba, ${me.first}!', style: h2Style),
                  const SizedBox(height: 8),
                  Text(
                    'Tell customers what you do. You’ll be matched to jobs using your skills.',
                    style: leadStyle,
                  ),
                  const SizedBox(height: 22),
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  if (_error != null) ...[
                    ErrorBanner(_error!),
                    DjButton(
                      'Retry loading options',
                      icon: Symbols.refresh_rounded,
                      onPressed: _loading ? null : _loadOptions,
                    ),
                  ],
                  DjField(
                    label: 'Your full name',
                    helper: 'As it is on your Ghana Card, e.g. Kwame Mensah.',
                    child: DjInput(
                      controller: _name,
                      hint: 'First and last name',
                      prefixIcon: Symbols.person_rounded,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (options != null) ...[
                    DjField(
                      label: 'Your trades',
                      helper: 'Pick every service you offer (up to 5). Jobs reach you for each one.',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in options.categories)
                            DjChip(
                              _categoryLabel(t),
                              icon: _categoryIcon(t.code),
                              active: _trades.contains(t.code),
                              onTap: () => setState(() {
                                if (_trades.contains(t.code)) {
                                  if (_trades.length == 1) return; // at least one trade
                                  _trades.remove(t.code);
                                  // drop the skills of a trade they no longer offer
                                  _skills.removeWhere((id) => options.skills.any((s) => s.code == id && s.category == t.code));
                                } else if (_trades.length < 5) {
                                  _trades.add(t.code);
                                }
                              }),
                            ),
                        ],
                      ),
                    ),
                    if (options.regions.isNotEmpty)
                      DjField(
                        label: 'Your region',
                        child: DjCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _regionCode.isEmpty ? null : _regionCode,
                              isExpanded: true,
                              hint: Text('Choose your region', style: dj(14, color: DJ.mute)),
                              items: [
                                for (final r in options.regions)
                                  DropdownMenuItem(value: r.code, child: Text(r.name, style: dj(14, weight: 650))),
                              ],
                              onChanged: (code) => setState(() {
                                _regionCode = code ?? _regionCode;
                                // keep the district only if it's in the new region
                                final d = options.districts.where((d) => d.code == _districtCode).firstOrNull;
                                if (d != null && d.region.isNotEmpty && d.region != _regionCode) _districtCode = '';
                              }),
                            ),
                          ),
                        ),
                      ),
                    if (options.districts.isNotEmpty)
                    DjField(
                      label: options.regions.isEmpty ? 'Your district' : 'Your district (optional)',
                      child: DjCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        onTap: () => _chooseDistrict(options.districts),
                        child: Row(
                          children: [
                            Icon(
                              Symbols.location_on_rounded,
                              size: 20,
                              color: DJ.mute,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _districtCode.isEmpty
                                    ? 'Choose your district'
                                    : options.districts
                                        .where(
                                          (district) =>
                                              district.code == _districtCode,
                                        )
                                        .firstOrNull
                                        ?.name ??
                                        'Choose your district',
                                style: dj(
                                  14,
                                  weight: _districtCode.isEmpty ? 500 : 700,
                                  color: _districtCode.isEmpty
                                      ? DJ.mute
                                      : DJ.navy,
                                ),
                              ),
                            ),
                            Icon(
                              Symbols.keyboard_arrow_down_rounded,
                              color: DJ.mute,
                            ),
                          ],
                        ),
                      ),
                    ),
                    DjField(
                      label: 'Your skills',
                      helper: 'Can’t find a skill? Add it — it’s usable straight away while our team reviews it.',
                      child: SkillPicker(
                        category: _tradeCode,
                        selected: _skills,
                        pending: _pending,
                        availableSkills: availableSkills,
                        availableCategories: pickerCategories,
                        // The API takes 1 to 5 skills in all, new ones included.
                        onToggle: (id) => setState(
                          () => _skills.contains(id)
                              ? _skills.remove(id)
                              : (_skills.length + _pending.length < 5 ? _skills.add(id) : null),
                        ),
                        onAddPending: (name) => setState(() {
                          if (_skills.length + _pending.length < 5) _pending.add(name);
                        }),
                        onRemovePending: (name) =>
                            setState(() => _pending.remove(name)),
                      ),
                    ),
                  ],
                  DjField(
                    label: 'Where do you work? (optional)',
                    helper: 'Add up to 10 areas, or skip this: jobs reach you based on where you are.',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DjInput(
                                controller: _areaController,
                                hint: 'e.g. East Legon or Adenta',
                                onSubmitted: (_) => _addArea(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconBtn(
                              Symbols.add_rounded,
                              bg: DJ.navy,
                              color: DJ.paper,
                              size: 44,
                              onTap: _areas.length < 10 ? _addArea : null,
                            ),
                          ],
                        ),
                        if (_areas.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final area in _areas)
                                DjChip(
                                  area,
                                  active: true,
                                  icon: Symbols.close_rounded,
                                  onTap: () =>
                                      setState(() => _areas.remove(area)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  DjField(
                    label: 'Years of experience',
                    bottom: 0,
                    child: DjCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$_years year${_years == 1 ? '' : 's'}',
                              style: dj(17, weight: 750),
                            ),
                          ),
                          IconBtn(
                            Symbols.remove_rounded,
                            bg: DJ.sand,
                            size: 40,
                            onTap: _years > 0
                                ? () => setState(() => _years--)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          IconBtn(
                            Symbols.add_rounded,
                            bg: DJ.navy,
                            color: DJ.paper,
                            size: 40,
                            onTap: () => setState(() => _years++),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            FooterBar(
              child: DjButton(
                'Continue',
                onPressed: _ok
                    ? () => context.read<SessionStore>().saveProfile(
                        name: _name.text,
                        trade: _categoryLabel(category!),
                        tradeCode: _tradeCode,
                        tradeCodes: _trades.toList(),
                        districtCode: _districtCode,
                        regionCode: _regionCode,
                        termsVersion: options!.termsVersion,
                        skills: _skills.toList(),
                        pending: _pending,
                        areas: _areas.isNotEmpty
                            ? _areas.toList()
                            : [options.districts.where((d) => d.code == _districtCode).firstOrNull?.name ?? options.regions.where((r) => r.code == _regionCode).firstOrNull?.name ?? _districtCode],
                        years: _years,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step});
  final int step;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Row(
      children: [
        for (var i = 1; i <= 3; i++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              height: 4,
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              decoration: BoxDecoration(
                color: i <= step ? DJ.gold : DJ.sand,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    ),
  );
}

class OnboardingProgress extends _Progress {
  const OnboardingProgress({required super.step});
}
