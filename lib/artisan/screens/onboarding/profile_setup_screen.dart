import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/artisan/widgets/trade_skills_picker.dart';
import 'package:djobs/core/widgets/ui.dart';

const trades = [
  ('Plumber', 'plumbing', Symbols.plumbing_rounded),
  ('Electrician', 'electrical', Symbols.electrical_services_rounded),
  ('Cleaner', 'cleaning', Symbols.cleaning_services_rounded),
  ('Handyman', 'handyman', Symbols.handyman_rounded),
  ('Mason & tiler', 'tiling', Symbols.grid_view_rounded),
];

List<String> artisanProfileMissingRequirements({
  required bool fullNameValid,
  required bool tradeSelected,
  required bool requiredLocationSelected,
  required int skillCount,
  required bool experienceValid,
}) => [
  if (!fullNameValid) 'Enter your first and last name',
  if (!tradeSelected) 'Choose at least one service',
  if (!requiredLocationSelected) 'Choose your region and district',
  if (skillCount < 1) 'Choose at least one skill',
  if (!experienceValid) 'Enter your years of experience (0 if you’re new)',
];

/// Onboarding step 1/3 — trade, skills (incl. artisan-suggested), areas, experience.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  /// The trades the artisan does, each with its skills (1 to 5; the first is the main one).
  List<TradePick> _picks = [];
  String get _tradeCode => _picks.isEmpty ? '' : _picks.first.trade;
  int get _skillCount => _picks.fold(0, (n, p) => n + p.count);
  String _districtCode = '', _regionCode = '';
  final Set<String> _areas = {};
  final _areaController = TextEditingController();
  final _districtSearch = TextEditingController();
  final _scrollController = ScrollController();
  final _firstNameKey = GlobalKey();
  final _lastNameKey = GlobalKey();
  final _tradeKey = GlobalKey();
  final _regionKey = GlobalKey();
  final _districtKey = GlobalKey();
  final _yearsKey = GlobalKey();
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _yearsFocus = FocusNode();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _yearsController;
  static String _startName(String n) =>
      const ['D-JOBS artisan', 'Artisan', 'D-JOBS customer'].contains(n.trim())
      ? ''
      : n;
  String get _fullName =>
      '${_firstName.text.trim()} ${_lastName.text.trim()}'.trim();
  bool get _nameOk =>
      _firstName.text.trim().isNotEmpty && _lastName.text.trim().isNotEmpty;
  int? get _yearsValue => int.tryParse(_yearsController.text.trim());
  bool get _yearsOk => _yearsValue != null && _yearsValue! >= 0;
  ArtisanRegistrationOptions? _options;
  bool _loading = true;
  bool _attemptedContinue = false;
  String? _error;

  List<String> get _missingRequirements => artisanProfileMissingRequirements(
    fullNameValid: _nameOk,
    tradeSelected: _tradeCode.isNotEmpty,
    requiredLocationSelected:
        _options != null &&
        (_options!.regions.isEmpty || _regionCode.isNotEmpty) &&
        (_options!.districts.isEmpty || _districtCode.isNotEmpty),
    skillCount: _skillCount,
    experienceValid: _yearsOk,
  );
  bool get _ok => _options != null && _missingRequirements.isEmpty;

  GlobalKey get _firstMissingFieldKey {
    if (_firstName.text.trim().isEmpty) return _firstNameKey;
    if (_lastName.text.trim().isEmpty) return _lastNameKey;
    if (_tradeCode.isEmpty) return _tradeKey;
    if (_options != null &&
        _options!.regions.isNotEmpty &&
        _regionCode.isEmpty) {
      return _regionKey;
    }
    if (_options != null &&
        _options!.districts.isNotEmpty &&
        _districtCode.isEmpty) {
      return _districtKey;
    }
    if (_skillCount == 0) return _tradeKey;
    return _yearsKey;
  }

  FocusNode? get _firstMissingFieldFocus {
    if (_firstName.text.trim().isEmpty) return _firstNameFocus;
    if (_lastName.text.trim().isEmpty) return _lastNameFocus;
    if (_tradeCode.isEmpty) return null;
    if (_options != null &&
        ((_options!.regions.isNotEmpty && _regionCode.isEmpty) ||
            (_options!.districts.isNotEmpty && _districtCode.isEmpty))) {
      return null;
    }
    if (_skillCount == 0) return null;
    if (!_yearsOk) return _yearsFocus;
    return null;
  }

  void _continue() {
    if (!_ok) {
      setState(() => _attemptedContinue = true);
      final key = _firstMissingFieldKey;
      final focus = _firstMissingFieldFocus;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final target = key.currentContext;
        if (!mounted || target == null) return;
        await Scrollable.ensureVisible(
          target,
          alignment: 0.18,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
        if (mounted) focus?.requestFocus();
      });
      return;
    }

    final options = _options!;
    final main = options.trade(_tradeCode);
    context.read<SessionStore>().saveProfile(
      name: _fullName,
      trade: main?.name ?? _tradeCode,
      tradeCode: _tradeCode,
      tradeCodes: [for (final p in _picks) p.trade],
      districtCode: _districtCode,
      regionCode: _regionCode,
      termsVersion: options.termsVersion,
      skills: [for (final p in _picks) ...p.skills],
      pending: [for (final p in _picks) ...p.newSkills],
      picks: _picks,
      tradesShape: options.hasTrades,
      areas: _areas.isNotEmpty
          ? _areas.toList()
          : [
              options.districts
                      .where((d) => d.code == _districtCode)
                      .firstOrNull
                      ?.name ??
                  options.regions
                      .where((r) => r.code == _regionCode)
                      .firstOrNull
                      ?.name ??
                  _districtCode,
            ],
      years: _yearsValue!,
    );
  }

  @override
  void dispose() {
    _areaController.dispose();
    _districtSearch.dispose();
    _scrollController.dispose();
    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _yearsFocus.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _yearsController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final name = _startName(context.read<SessionStore>().me?.name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    _firstName = TextEditingController(text: name.firstOrNull ?? '');
    _lastName = TextEditingController(
      text: name.length > 1 ? name.skip(1).join(' ') : '',
    );
    _yearsController = TextEditingController();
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
      if (options.trades.isEmpty ||
          (options.districts.isEmpty && options.regions.isEmpty)) {
        throw const FormatException(
          'No services or regions are available yet. Tap Retry.',
        );
      }
      if (!mounted) return;
      setState(() {
        _options = options;
        final me = context.read<SessionStore>().me;
        // Coming back from step 2 keeps what was picked.
        final before = me == null
            ? const <TradePick>[]
            : me.tradePicks.isNotEmpty
            ? me.tradePicks
            : [
                for (final t in me.trades)
                  if (t.skills.isNotEmpty) t.toPick(),
              ];
        _picks = [
          for (final p in before)
            if (options.trade(p.trade) != null && p.valid) p.copy(),
        ];
        _districtCode = before.isNotEmpty ? me!.districtCode : '';
        _regionCode = before.isNotEmpty ? me!.regionCode : '';
        if (before.isNotEmpty) {
          _areas
            ..clear()
            ..addAll(
              me!.areas.where(
                (a) =>
                    !options.districts.any((d) => d.name == a || d.code == a),
              ),
            );
          _yearsController.text = me!.years.toString();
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
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: Text(district.name, style: dj(15, weight: 650)),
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
                        onTap: () => Navigator.pop(sheetContext, district.code),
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Your profile',
              sub: 'Step 1 of 3',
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
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      key: _firstNameKey,
                      label: 'First name',
                      child: DjInput(
                        controller: _firstName,
                        focusNode: _firstNameFocus,
                        hint: 'e.g. Kwame',
                        prefixIcon: Symbols.person_rounded,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.givenName],
                        error:
                            _attemptedContinue && _firstName.text.trim().isEmpty
                            ? 'Enter your first name'
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DjField(
                      key: _lastNameKey,
                      label: 'Last name',
                      helper:
                          'Enter your name as it appears on your Ghana Card.',
                      child: DjInput(
                        controller: _lastName,
                        focusNode: _lastNameFocus,
                        hint: 'e.g. Mensah',
                        prefixIcon: Symbols.person_rounded,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.familyName],
                        error:
                            _attemptedContinue && _lastName.text.trim().isEmpty
                            ? 'Enter your last name'
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (options != null) ...[
                      DjField(
                        key: _tradeKey,
                        label: 'What work do you do?',
                        helper: 'Pick your service, then the skills you do in it. Add up to 5 services; the first is your main one.',
                        child: TradeSkillsPicker(
                          options: options,
                          picks: _picks,
                          showErrors: _attemptedContinue,
                          onChanged: (next) => setState(() => _picks = next),
                        ),
                      ),
                      if (options.regions.isNotEmpty)
                        DjField(
                          key: _regionKey,
                          label: 'Your region',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DjCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                border:
                                    _attemptedContinue && _regionCode.isEmpty
                                    ? DJ.red
                                    : null,
                                borderWidth:
                                    _attemptedContinue && _regionCode.isEmpty
                                    ? 2
                                    : 1,
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _regionCode.isEmpty
                                        ? null
                                        : _regionCode,
                                    isExpanded: true,
                                    hint: Text(
                                      'Choose your region',
                                      style: dj(14, color: DJ.mute),
                                    ),
                                    items: [
                                      for (final r in options.regions)
                                        DropdownMenuItem(
                                          value: r.code,
                                          child: Text(
                                            r.name,
                                            style: dj(14, weight: 650),
                                          ),
                                        ),
                                    ],
                                    onChanged: (code) => setState(() {
                                      _regionCode = code ?? _regionCode;
                                      // A district from another region no longer fits.
                                      final d = options.districts
                                          .where((d) => d.code == _districtCode)
                                          .firstOrNull;
                                      if (d != null &&
                                          d.region.isNotEmpty &&
                                          d.region != _regionCode) {
                                        _districtCode = '';
                                      }
                                    }),
                                  ),
                                ),
                              ),
                              if (_attemptedContinue && _regionCode.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 7),
                                  child: Text(
                                    'Choose your region',
                                    style: dj(12.5, color: DJ.red, weight: 600),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (options.districts.isNotEmpty)
                        DjField(
                          key: _districtKey,
                          label: 'Your district',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DjCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                border:
                                    _attemptedContinue && _districtCode.isEmpty
                                    ? DJ.red
                                    : null,
                                borderWidth:
                                    _attemptedContinue && _districtCode.isEmpty
                                    ? 2
                                    : 1,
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
                                                            district.code ==
                                                            _districtCode,
                                                      )
                                                      .firstOrNull
                                                      ?.name ??
                                                  'Choose your district',
                                        style: dj(
                                          14,
                                          weight: _districtCode.isEmpty
                                              ? 500
                                              : 700,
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
                              if (_attemptedContinue && _districtCode.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 7),
                                  child: Text(
                                    'Choose your district',
                                    style: dj(12.5, color: DJ.red, weight: 600),
                                  ),
                                ),
                            ],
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
                      key: _yearsKey,
                      label: 'Years of experience',
                      helper: 'Enter 0 if you’re new to this work.',
                      bottom: 0,
                      child: DjInput(
                        controller: _yearsController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        hint: 'e.g. 5',
                        prefixIcon: Symbols.work_history_rounded,
                        error: _attemptedContinue && !_yearsOk
                            ? 'Enter a whole number of years'
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FooterBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_options != null && !_ok) ...[
                    RegistrationContinueHint(
                      message:
                          _missingRequirements.take(2).join(' · ') +
                          (_missingRequirements.length > 2
                              ? ' · +${_missingRequirements.length - 2} more'
                              : ''),
                    ),
                    const SizedBox(height: 8),
                  ],
                  DjButton(
                    'Continue',
                    onPressed: _loading || options == null ? null : _continue,
                  ),
                ],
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
