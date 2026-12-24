import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/customer/state/trade_catalog.dart';
import 'package:djobs/customer/screens/auth/auth_widgets.dart' show h2Style, leadStyle;
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/customer/screens/request/attachments.dart';
import 'package:djobs/customer/screens/request/nearby_check.dart';
import 'package:djobs/core/data/models.dart' show Address;
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/weather/weather_card.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/estimates/estimates_screen.dart';
import 'package:djobs/customer/screens/onboarding/add_address_screen.dart';

class RequestScreen extends StatefulWidget {
  RequestScreen({super.key, this.edit = false});

  /// Change the open request: it is withdrawn and the new one goes out.
  final bool edit;
  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

/// Booking in three steps: the service, what you need in it (1 to 5 skills), then the
/// job in your own words with photos, place and urgency.
class _RequestScreenState extends State<RequestScreen> {
  late final JobStore _store = context.read<JobStore>();
  late final bool _real = context.read<AccountStore>().user != null;
  late final _desc = TextEditingController(
    text: widget.edit
        ? _store.job?.desc ?? ''
        : _store.draftDesc ?? (!_real && _store.draftCategory == 'plumbing' ? 'Kitchen sink is leaking under the cabinet. Water collects every evening.' : ''),
  );
  late String _urgency = widget.edit ? (_store.job?.urgency ?? 'Today') : 'Today';
  late List<DraftMedia> _media = widget.edit ? [..._store.media] : [];
  late String _trade = widget.edit ? (_store.job?.category ?? _store.draftCategory) : _store.draftCategory;
  late final List<String> _skills = [
    ...(widget.edit ? (_store.job?.skills ?? const <String>[]) : _store.draftSkills),
  ];
  final _pages = PageController();
  final _skillSearch = TextEditingController();
  final _tradeSearch = TextEditingController();
  String _skillQ = '', _tradeQ = '';
  int _step = 0;
  bool _sending = false, _tried = false;
  ArtisanRegistrationOptions? _options;
  bool _loadingOptions = true;
  Set<String> _suggested = {};
  bool _suggesting = false;
  String _suggestedFor = '';

  /// Where this job is, when it isn't the saved address (current location or a pin).
  Address? _picked;
  int get _photos => _media.where((m) => m.kind == 'photo').length;
  int get _voice => _media.where((m) => m.kind == 'voice').fold(0, (a, m) => a + m.seconds);
  int get _video => _media.where((m) => m.kind == 'video').fold(0, (a, m) => a + m.seconds);
  Timer? _debounce;
  String _matchText = '';

  static const _maxSkills = 5, _minDesc = 10, _maxDesc = 1000;

  @override
  void initState() {
    super.initState();
    _matchText = _desc.text;
    _loadOptions();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pages.dispose();
    _skillSearch.dispose();
    _tradeSearch.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _loadOptions({bool refresh = false}) async {
    setState(() => _loadingOptions = true);
    final o = await TradeCatalog.load(context.read<DjobsApi>(), refresh: refresh);
    if (!mounted) return;
    setState(() {
      _options = o;
      _loadingOptions = false;
      // Keep only skills that belong to the chosen service.
      final t = _tradeOption;
      if (t != null && t.skills.isNotEmpty) {
        _skills.retainWhere((c) => t.skill(c) != null);
      }
    });
    if (widget.edit && _skills.isNotEmpty && mounted) _jump(2, animate: false);
  }

  List<TradeOption> get _trades => _options?.trades ?? TradeCatalog.fallback();
  TradeOption? get _tradeOption => _trades.where((t) => t.code == _trade).firstOrNull;
  bool get _needsSkills => (_tradeOption?.skills.isNotEmpty ?? false);
  int get _descLen => _desc.text.trim().length;
  bool get _descOk => (_descLen >= _minDesc && _descLen <= _maxDesc) || ((_voice > 0 || _video > 0) && _descLen <= _maxDesc);
  bool get _skillsOk => !_needsSkills || _skills.isNotEmpty;
  bool get _ok => _tradeOption != null && _skillsOk && _descOk;

  void _jump(int step, {bool animate = true}) {
    FocusScope.of(context).unfocus();
    final s = step.clamp(0, 2);
    setState(() => _step = s);
    if (!_pages.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(s);
      });
      return;
    }
    if (animate && !calm(context)) {
      _pages.animateToPage(s, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    } else {
      _pages.jumpToPage(s);
    }
    if (s == 1) _suggestFromText();
  }

  void _pickTrade(String code) {
    HapticFeedback.selectionClick();
    setState(() {
      if (code != _trade) {
        _skills.clear();
        _suggested = {};
        _suggestedFor = '';
      }
      _trade = code;
      _skillSearch.clear();
      _skillQ = '';
    });
    _store.startDraft(code, desc: _desc.text);
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (mounted && _step == 0) _jump(1);
    });
  }

  void _toggleSkill(String code) {
    if (_skills.contains(code)) {
      HapticFeedback.selectionClick();
      setState(() => _skills.remove(code));
      return;
    }
    if (_skills.length >= _maxSkills) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('You can choose up to 5. Remove one to add another.')));
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _skills.add(code));
  }

  /// Pre-selects skills from what the customer wrote (POST /match/suggest); they can change it.
  Future<void> _suggestFromText() async {
    final text = _desc.text.trim();
    final api = context.read<DjobsApi>();
    final t = _tradeOption;
    if (!_real || t == null || t.skills.isEmpty || text.length < 6) return;
    final key = '$_trade|$text';
    if (key == _suggestedFor) return;
    _suggestedFor = key;
    setState(() => _suggesting = true);
    try {
      final address = _picked ?? context.read<AuthStore>().address;
      final r = await api.suggestMatch(
        text.length > 1000 ? text.substring(0, 1000) : text,
        category: _trade,
        location: address?.lat == null ? null : {'lat': address!.lat, 'lng': address.lng},
      );
      if (!mounted || _suggestedFor != key) return;
      final codes = [
        for (final s in (r['skills'] as List? ?? const []))
          if (s is Map && s['code'] is String && t.skill(s['code'] as String) != null) s['code'] as String,
      ].take(3).toList();
      setState(() {
        _suggested = codes.toSet();
        // First time on this step: pre-select them, the customer can untick.
        if (_skills.isEmpty) _skills.addAll(codes.take(_maxSkills));
      });
    } on ApiException {
      // Not needed to book.
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  Future<bool> _back() async {
    if (_sending) return false;
    if (_step > 0) {
      _jump(_step - 1);
      return false;
    }
    return true;
  }

  /// Saved address, where the phone is now, or a searched / pinned spot.
  Future<void> _chooseLocation() async {
    final saved = context.read<AuthStore>().address;
    final pick = await showDjSheet<String>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Where is the job?', style: djDisplay(22)),
          SizedBox(height: 14),
          if (saved != null)
            _LocOption(Symbols.home_rounded, saved.label, '${saved.line}, ${saved.area}', () => Navigator.pop(ctx, 'saved')),
          _LocOption(Symbols.my_location_rounded, 'My current location', 'Use where this phone is now', () => Navigator.pop(ctx, 'here')),
          _LocOption(Symbols.search_rounded, 'Search or pin on the map', 'Find a place, then drag the pin to the gate', () => Navigator.pop(ctx, 'map')),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'saved':
        setState(() => _picked = null);
      case 'here':
        final bar = ScaffoldMessenger.of(context);
        bar.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, duration: Duration(seconds: 15), content: Text('Finding your exact location…')));
        try {
          final at = await currentSpot(); // waits for an accurate GPS fix
          final s = await Geo.reverse(at);
          if (!mounted) return;
          bar.hideCurrentSnackBar();
          setState(() => _picked = Address(label: 'Current location', line: s?.line.isNotEmpty == true ? s!.line : 'Pinned location', area: s?.area ?? '', lat: at.latitude, lng: at.longitude));
          final acc = lastFix?.accuracy;
          if (acc != null) bar.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text('Got you, accurate to ±${acc.round()} m. Not quite right? Tap Change → Search or pin on the map.')));
        } catch (e) {
          if (!mounted) return;
          bar.hideCurrentSnackBar();
          final settings = e == preciseOff || '$e'.contains('blocked');
          bar.showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 8),
            content: Text(e is String ? e : 'We couldn’t find your location. Try searching instead.'),
            action: settings ? SnackBarAction(label: 'Settings', onPressed: Geolocator.openAppSettings) : null,
          ));
        }
      case 'map':
        final a = await Navigator.of(context).push<Address>(MaterialPageRoute(builder: (_) => AddAddressScreen(pickOnly: true)));
        if (a != null && mounted) setState(() => _picked = a);
    }
  }

  void _onDesc(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _matchText = _desc.text);
    });
  }

  Future<void> _submit() async {
    if (!_ok) {
      setState(() => _tried = true);
      if (!_skillsOk) _jump(1);
      return;
    }
    final address = _picked ?? context.read<AuthStore>().address;
    final skills = _needsSkills ? [..._skills] : <String>[];
    if (widget.edit) {
      setState(() => _sending = true);
      _store.draftCategory = _trade;
      final err = await _store.editAndResend(desc: _desc.text.trim(), urgency: _urgency, media: _media, address: address, skills: skills);
      if (!mounted) return;
      setState(() => _sending = false);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(err)));
        return;
      }
      Navigator.of(context).pop();
      return;
    }
    _store.draftCategory = _trade;
    _store.submit(desc: _desc.text.trim(), urgency: _urgency, photos: _photos, voice: _voice, video: _video, address: address, media: _media, skills: skills);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => EstimatesScreen()));
  }

  String get _stepTitle => switch (_step) {
    0 => 'Service',
    1 => 'What you need',
    _ => 'Describe the job',
  };

  @override
  Widget build(BuildContext context) {
    final address = _picked ?? context.watch<AuthStore>().address;
    final t = _tradeOption;
    return PopScope(
      canPop: _step == 0 && !_sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  TopBar(
                    title: widget.edit ? 'Edit your request' : 'Book a service',
                    sub: 'Step ${_step + 1} of 3 · $_stepTitle',
                    onBack: _sending ? null : () async {
                      if (await _back() && context.mounted) Navigator.pop(context);
                    },
                  ),
                  _Stepper(
                    step: _step,
                    done: [t != null, _skillsOk && t != null, _descOk],
                    onTap: (i) {
                      if (i < _step || (i == 1 && t != null) || (i == 2 && t != null && _skillsOk)) _jump(i);
                    },
                  ),
                  _Summary(
                    step: _step,
                    trade: t,
                    skills: [for (final c in _skills) t?.skill(c)?.name ?? skillName(c)],
                    onTrade: () => _jump(0),
                    onSkills: () => _jump(1),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      physics: const NeverScrollableScrollPhysics(),
                      onPageChanged: (i) => setState(() => _step = i),
                      children: [
                        _KeepAlive(child: _servicePage()),
                        _KeepAlive(child: _skillsPage(t)),
                        _KeepAlive(child: _detailsPage(t, address)),
                      ],
                    ),
                  ),
                  FooterBar(child: _footer(t)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(TradeOption? t) {
    if (_step == 0) {
      return DjButton(
        t == null ? 'Choose a service' : 'Continue with ${t.name}',
        icon: t == null ? null : Symbols.arrow_forward_rounded,
        onPressed: t == null ? null : () => _jump(1),
      );
    }
    if (_step == 1) {
      final n = _skills.length;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_needsSkills && n == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Choose at least one. Not sure? Choose the general one.', textAlign: TextAlign.center, style: dj(12.5, color: _tried ? DJ.red : DJ.mute, weight: 650)),
            ),
          DjButton(
            !_needsSkills ? 'Continue' : n == 0 ? 'Choose what you need' : 'Continue · $n chosen',
            icon: _skillsOk ? Symbols.arrow_forward_rounded : null,
            onPressed: _skillsOk ? () => _jump(2) : null,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.edit)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Your request goes out again with these changes. Estimates you already have will be cleared.', textAlign: TextAlign.center, style: dj(12.5, color: DJ.mute, height: 1.4)),
          )
        else if (!_descOk)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _descLen > _maxDesc ? 'Keep the description under $_maxDesc characters.' : 'Describe the job in at least $_minDesc characters, or add a voice note or video.',
              textAlign: TextAlign.center,
              style: dj(12.5, color: _tried ? DJ.red : DJ.mute, weight: 650),
            ),
          ),
        DjButton(
          widget.edit ? 'Send the changes' : 'Send to available artisans',
          icon: widget.edit ? Symbols.restart_alt_rounded : Symbols.campaign_rounded,
          loading: _sending,
          onPressed: _sending ? null : (_ok ? _submit : () => setState(() => _tried = true)),
        ),
      ],
    );
  }

  // ───── step 1: the service ─────
  Widget _servicePage() {
    final q = _tradeQ.trim().toLowerCase();
    final list = _trades.where((t) => q.isEmpty || t.name.toLowerCase().contains(q) || t.skills.any((s) => s.matches(q))).toList();
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Reveal(child: Text('What do you need help with?', style: h2Style)),
        const SizedBox(height: 6),
        Reveal(index: 1, child: Text('Pick the service. Next you choose exactly what you need.', style: leadStyle)),
        const SizedBox(height: 16),
        if (_trades.length > 6)
          Reveal(
            index: 2,
            child: DjInput(
              controller: _tradeSearch,
              hint: 'Search: leak, wiring, AC, cleaning…',
              prefixIcon: Symbols.search_rounded,
              suffix: _tradeQ.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Symbols.close_rounded), onPressed: () => setState(() { _tradeSearch.clear(); _tradeQ = ''; })),
              onChanged: (v) => setState(() => _tradeQ = v),
            ),
          ),
        const SizedBox(height: 14),
        if (_loadingOptions && _options == null)
          _ShimmerGrid()
        else ...[
          if (_options == null && _real)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(Symbols.cloud_off_rounded, size: 18, color: DJ.mute),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Couldn’t load every service. Showing the main ones.', style: dj(12.5, color: DJ.mute))),
                  TextButton(onPressed: () => _loadOptions(refresh: true), child: Text('Retry', style: dj(13, weight: 750, color: DJ.teal))),
                ],
              ),
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Column(
                children: [
                  Icon(Symbols.search_off_rounded, size: 40, color: DJ.faint),
                  const SizedBox(height: 8),
                  Text('No service matches “${_tradeQ.trim()}”', textAlign: TextAlign.center, style: dj(15, weight: 750)),
                  const SizedBox(height: 4),
                  Text('Try another word, or choose Handyman for general fixes.', textAlign: TextAlign.center, style: dj(13, color: DJ.mute)),
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 160).floor().clamp(2, 4);
              final w = (box.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, t) in list.indexed)
                    SizedBox(
                      width: w,
                      child: Reveal(
                        key: ValueKey('svc-${t.code}'),
                        index: i < 12 ? i : 12,
                        from: const Offset(0, 18),
                        child: _ServiceTile(trade: t, on: t.code == _trade && _step >= 0 && _tradeOption != null, onTap: () => _pickTrade(t.code)),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  // ───── step 2: what you need ─────
  Widget _skillsPage(TradeOption? t) {
    if (t == null) return const SizedBox.shrink();
    final q = _skillQ.trim().toLowerCase();
    final general = generalSkill(t);
    final popular = t.skills.where((s) => s.popular).toList();
    final rest = t.skills.where((s) => !s.popular).toList();
    final hits = q.isEmpty ? const <TradeSkill>[] : t.skills.where((s) => s.matches(q)).toList();
    final suggested = [for (final c in _suggested) ?t.skill(c)];
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Reveal(
          child: Row(
            children: [
              IconTile(t.icon, size: 52, radius: 16, fill: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('What do you need?', style: djDisplay(22, weight: 800)),
                    Text('${t.name} · choose up to $_maxSkills', style: dj(13.5, color: DJ.mute, weight: 650)),
                  ],
                ),
              ),
              _CountRing(count: _skills.length, max: _maxSkills),
            ],
          ),
        ),
        if (!_needsSkills) ...[
          const SizedBox(height: 18),
          Text('Nothing to choose for this service. Tap Continue and describe the job.', style: dj(14, color: DJ.mute)),
        ] else ...[
          if (_suggesting || suggested.isNotEmpty) ...[
            const SizedBox(height: 16),
            Reveal(
              index: 1,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Symbols.auto_awesome_rounded, size: 17, color: DJ.teal),
                        const SizedBox(width: 6),
                        Expanded(child: Text('FROM WHAT YOU WROTE', style: dj(12, weight: 800, color: DJ.teal, spacing: .08))),
                        if (_suggesting) Spinner(size: 12),
                      ],
                    ),
                    if (suggested.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final s in suggested) _NeedChip(s.name, on: _skills.contains(s.code), onTap: () => _toggleSkill(s.code)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('We ticked these for you. Change them if they’re not right.', style: dj(12, color: DJ.teal)),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (general != null) ...[
            const SizedBox(height: 12),
            Reveal(
              index: 2,
              child: _NotSure(skill: general, on: _skills.contains(general.code), onTap: () => _toggleSkill(general.code)),
            ),
          ],
          if (t.skills.length > 6) ...[
            const SizedBox(height: 14),
            DjInput(
              controller: _skillSearch,
              hint: 'Search ${t.name.toLowerCase()}',
              prefixIcon: Symbols.search_rounded,
              suffix: _skillQ.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Symbols.close_rounded), onPressed: () => setState(() { _skillSearch.clear(); _skillQ = ''; })),
              onChanged: (v) => setState(() => _skillQ = v),
            ),
          ],
          if (q.isNotEmpty) ...[
            SectionLabel(hits.isEmpty ? 'No match' : 'Matching', top: 18),
            if (hits.isEmpty)
              Text('Nothing like “${_skillQ.trim()}” here. ${general == null ? 'Pick the closest one.' : 'Choose “${general.name}” and describe the job next.'}', style: dj(13.5, color: DJ.mute, height: 1.4))
            else
              _NeedList(skills: hits, selected: _skills, onToggle: _toggleSkill),
          ] else ...[
            if (popular.isNotEmpty) ...[
              SectionLabel('Most booked', top: 18),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = (box.maxWidth / 165).floor().clamp(2, 4);
                  final w = (box.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (i, s) in popular.indexed)
                        SizedBox(
                          width: w,
                          child: Reveal(index: i < 8 ? i : 8, from: const Offset(0, 14), child: _NeedTile(skill: s, on: _skills.contains(s.code), onTap: () => _toggleSkill(s.code))),
                        ),
                    ],
                  );
                },
              ),
            ],
            if (rest.isNotEmpty) ...[
              SectionLabel(popular.isEmpty ? 'Choose' : 'More'),
              _NeedList(skills: rest, selected: _skills, onToggle: _toggleSkill),
            ],
          ],
        ],
      ],
    );
  }

  // ───── step 3: the job in your own words ─────
  Widget _detailsPage(TradeOption? t, Address? address) {
    final cat = t?.code ?? _trade;
    final over = _descLen > _maxDesc;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        DjField(
          label: 'Describe the job',
          helper: 'In your own words. Example: “Water is leaking under the kitchen sink.”',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DjInput(
                controller: _desc,
                hint: 'What’s wrong, where, and since when?',
                maxLines: 5,
                minLines: 3,
                onChanged: _onDesc,
                textCapitalization: TextCapitalization.sentences,
                error: _tried && !_descOk ? (over ? 'Keep it under $_maxDesc characters' : 'Write at least $_minDesc characters') : null,
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text('$_descLen / $_maxDesc', style: dj(12, color: over ? DJ.red : DJ.mute, tabular: true)),
              ),
            ],
          ),
        ),
        DjField(
          label: 'Show us the problem',
          helper: 'A short video, a voice note or photos help artisans give an accurate estimate.',
          child: AttachmentPicker(media: _media, onChanged: (m) => setState(() => _media = m)),
        ),
        DjField(
          label: 'Where is the job?',
          child: DjCard(
            padding: EdgeInsets.all(14),
            onTap: _chooseLocation,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (mapsOn && address?.lat != null && address?.lng != null) ...[
                  IgnorePointer(child: SpotMap(key: ValueKey('${address!.lat},${address.lng}'), at: LatLng(address.lat!, address.lng!), height: 120)),
                  SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Icon(address?.label == 'Current location' ? Symbols.my_location_rounded : Symbols.home_pin_rounded, size: 24, color: DJ.teal, fill: 1),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(address?.label ?? 'Add address', style: dj(15, weight: 650)),
                          if (address != null) Text('${address.line}, ${address.area}', style: dj(13, color: DJ.mute)),
                        ],
                      ),
                    ),
                    Text('Change', style: dj(13.5, weight: 700, color: DJ.teal)),
                  ],
                ),
              ],
            ),
          ),
        ),
        DjField(
          label: 'How urgent is this?',
          bottom: 0,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in ['As soon as possible', 'Today', 'This week', 'Flexible'])
                DjChip(u, active: _urgency == u, onTap: () => setState(() => _urgency = u)),
            ],
          ),
        ),
        if (_real && address?.lat != null && address?.lng != null)
          NearbyCheck(text: _matchText, category: cat, lat: address!.lat!, lng: address.lng!),
        if (address != null && Weather.enabled) ...[
          SizedBox(height: 18),
          WeatherCard(address: address, category: cat, urgency: _urgency),
        ],
      ],
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Three steps with a sliding gold fill; finished steps can be tapped to go back.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.step, required this.done, required this.onTap});
  final int step;
  final List<bool> done;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    const labels = ['Service', 'What you need', 'Details'];
    final d = Duration(milliseconds: calm(context) ? 0 : 380);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: Semantics(
                button: true,
                label: 'Step ${i + 1}, ${labels[i]}',
                selected: i == step,
                child: Tap(
                  onTap: () => onTap(i),
                  child: Padding(
                    padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedContainer(
                          duration: d,
                          curve: Curves.easeOutCubic,
                          height: 5,
                          decoration: BoxDecoration(
                            color: i < step || (i == step) ? DJ.gold : DJ.sand,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            AnimatedSwitcher(
                              duration: d,
                              child: Icon(
                                i < step && done[i] ? Symbols.check_circle_rounded : Symbols.circle_rounded,
                                key: ValueKey('${i < step && done[i]}-$i'),
                                size: 14,
                                fill: i <= step ? 1 : 0,
                                color: i <= step ? DJ.goldInk : DJ.faint,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: AnimatedDefaultTextStyle(
                                duration: d,
                                style: dj(11.5, weight: i == step ? 800 : 650, color: i == step ? DJ.navy : DJ.mute),
                                child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What's chosen so far, as small chips under the steps (tap to change).
class _Summary extends StatelessWidget {
  const _Summary({required this.step, required this.trade, required this.skills, required this.onTrade, required this.onSkills});
  final int step;
  final TradeOption? trade;
  final List<String> skills;
  final VoidCallback onTrade, onSkills;

  @override
  Widget build(BuildContext context) {
    final show = step > 0 && trade != null;
    return AnimatedSize(
      duration: Duration(milliseconds: calm(context) ? 0 : 260),
      curve: Curves.easeOutCubic,
      child: !show
          ? const SizedBox(width: double.infinity)
          : SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                children: [
                  _SummaryChip(icon: trade!.icon, label: trade!.name, strong: true, onTap: onTrade),
                  if (step > 1)
                    for (final s in skills) _SummaryChip(label: s, onTap: onSkills),
                ],
              ),
            ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({this.icon, required this.label, this.strong = false, required this.onTap});
  final IconData? icon;
  final String label;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Tap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: strong ? DJ.navy : DJ.tealSoft, borderRadius: BorderRadius.circular(20)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 15, color: strong ? DJ.paper : DJ.teal, fill: 1), const SizedBox(width: 5)],
            Text(label, style: dj(12.5, weight: 750, color: strong ? DJ.paper : DJ.teal)),
          ],
        ),
      ),
    ),
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.trade, required this.on, required this.onTap});
  final TradeOption trade;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final examples = trade.skills.take(2).map((s) => s.name).join(' · ');
    return Semantics(
      button: true,
      selected: on,
      label: trade.name,
      child: Tap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 118),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? DJ.navy : DJ.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? DJ.navy : DJ.line, width: on ? 1.6 : 1),
            boxShadow: on ? [BoxShadow(color: DJ.navy.withValues(alpha: .22), blurRadius: 16, offset: const Offset(0, 6))] : DJ.lift(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(trade.icon, size: 40, radius: 12, bg: on ? DJ.gold : DJ.tealSoft, fg: on ? DJ.brandNavy : DJ.teal, fill: true),
                  const Spacer(),
                  AnimatedScale(
                    scale: on ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: Icon(Symbols.check_circle_rounded, color: DJ.gold, fill: 1),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(trade.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(14, weight: 800, height: 1.2, color: on ? DJ.paper : DJ.navy)),
              if (examples.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(examples, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(11.5, height: 1.3, color: on ? DJ.paper.withValues(alpha: .75) : DJ.mute)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ShimmerGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cols = (box.maxWidth / 160).floor().clamp(2, 4);
      final w = (box.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < 8; i++)
            SizedBox(
              width: w,
              height: 118,
              child: Shimmer(height: 118, radius: 18),
            ),
        ],
      );
    },
  );
}

/// How many are chosen, as a small ring that fills up to [max].
class _CountRing extends StatelessWidget {
  const _CountRing({required this.count, required this.max});
  final int count, max;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: count / max),
    duration: Duration(milliseconds: calm(context) ? 0 : 360),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(value: v, strokeWidth: 4, backgroundColor: DJ.sand, color: count >= max ? DJ.gold : DJ.teal),
          Text('$count/$max', style: dj(11.5, weight: 850, tabular: true)),
        ],
      ),
    ),
  );
}

class _NotSure extends StatelessWidget {
  const _NotSure({required this.skill, required this.on, required this.onTap});
  final TradeSkill skill;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: on ? DJ.goldSoft : DJ.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? DJ.gold : DJ.line, width: on ? 1.6 : 1),
      ),
      child: Row(
        children: [
          Icon(Symbols.help_rounded, color: DJ.goldInk, fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Not sure? ', style: dj(13.5, weight: 800, color: DJ.goldInk)),
                TextSpan(text: 'Choose “${skill.name}” and describe the job next.', style: dj(13.5, color: DJ.goldInk)),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          Icon(on ? Symbols.check_circle_rounded : Symbols.add_circle_rounded, color: DJ.goldInk, fill: on ? 1 : 0),
        ],
      ),
    ),
  );
}

class _NeedTile extends StatelessWidget {
  const _NeedTile({required this.skill, required this.on, required this.onTap});
  final TradeSkill skill;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: skill.name,
    child: Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? DJ.teal : DJ.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? DJ.teal : DJ.line, width: 1.4),
          boxShadow: on ? [BoxShadow(color: DJ.teal.withValues(alpha: .25), blurRadius: 12, offset: const Offset(0, 4))] : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(skill.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: dj(13.5, weight: 800, height: 1.25, color: on ? DJ.white : DJ.navy))),
                const SizedBox(width: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: Icon(on ? Symbols.check_circle_rounded : Symbols.add_circle_rounded, key: ValueKey(on), size: 20, fill: on ? 1 : 0, color: on ? DJ.white : DJ.faint),
                ),
              ],
            ),
            if (skill.description != null && skill.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(skill.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(11.5, height: 1.3, color: on ? DJ.white.withValues(alpha: .85) : DJ.mute)),
            ],
          ],
        ),
      ),
    ),
  );
}

class _NeedList extends StatelessWidget {
  const _NeedList({required this.skills, required this.selected, required this.onToggle});
  final List<TradeSkill> skills;
  final List<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => DjCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, s) in skills.indexed) ...[
          if (i > 0) Divider(height: 1, color: DJ.line, indent: 52),
          InkWell(
            onTap: () => onToggle(s.code),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: selected.contains(s.code) ? DJ.teal : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: selected.contains(s.code) ? DJ.teal : DJ.faint, width: 1.6),
                    ),
                    child: selected.contains(s.code) ? Icon(Symbols.check_rounded, size: 17, color: DJ.white) : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: dj(14.5, weight: 700)),
                        if (s.description != null && s.description!.trim().isNotEmpty)
                          Text(s.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.mute, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class _NeedChip extends StatelessWidget {
  const _NeedChip(this.label, {required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: on ? DJ.navy : DJ.white, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(on ? Symbols.check_rounded : Symbols.add_rounded, size: 15, color: on ? DJ.paper : DJ.navy),
          const SizedBox(width: 4),
          Text(label, style: dj(13, weight: 700, color: on ? DJ.paper : DJ.navy)),
        ],
      ),
    ),
  );
}

/// Simulated recorder: record → stop. Swap for camera/record packages.
class Recorder extends StatefulWidget {
  Recorder({super.key, required this.video, required this.onDone});
  final bool video;
  final ValueChanged<int> onDone;
  @override
  State<Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<Recorder> {
  Timer? _t;
  int _sec = 0;
  bool _rec = false;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _rec = true;
      _sec = 0;
    });
    _t = Timer.periodic(Duration(seconds: 1), (_) => setState(() => _sec++));
  }

  void _stop() {
    _t?.cancel();
    widget.onDone(max(_sec, widget.video ? 14 : 9));
  }

  @override
  Widget build(BuildContext context) {
    if (_rec) {
      return Container(
        height: 112,
        padding: EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            PulseDot(color: DJ.red, size: 10),
            SizedBox(width: 4),
            Expanded(
              child: Text('0:${_sec.toString().padLeft(2, '0')}', maxLines: 1, softWrap: false, style: dj(15, weight: 700, color: DJ.red, tabular: true)),
            ),
            Tap(
              onTap: _stop,
              child: Container(
                height: 36,
                padding: EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: DJ.red, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Icon(Symbols.stop_rounded, fill: 1, size: 18, color: DJ.white),
                    SizedBox(width: 4),
                    Text('Stop', style: dj(14, weight: 700, color: DJ.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    final tint = widget.video ? DJ.teal : const Color(0xFF6366F1);
    return Tap(
      onTap: _start,
      child: Container(
        height: 112,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.lift()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: tint.withValues(alpha: .12), shape: BoxShape.circle),
              child: Icon(widget.video ? Symbols.videocam_rounded : Symbols.mic_rounded, size: 22, color: tint, fill: 1),
            ),
            const Spacer(),
            Text(widget.video ? 'Record video' : 'Voice note', style: dj(15, weight: 700)),
            Text(widget.video ? 'Up to 60 seconds' : 'Up to 2 minutes', style: dj(12, color: DJ.mute)),
          ],
        ),
      ),
    );
  }
}

class RecordedClip extends StatefulWidget {
  RecordedClip({super.key, required this.video, required this.seconds, this.onDelete, this.dense = false});
  final bool video, dense;
  final int seconds;
  final VoidCallback? onDelete;
  @override
  State<RecordedClip> createState() => _RecordedClipState();
}

class _RecordedClipState extends State<RecordedClip> {
  bool _playing = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    setState(() => _playing = !_playing);
    _t?.cancel();
    if (_playing) _t = Timer(Duration(milliseconds: 2500), () => setState(() => _playing = false));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(10),
      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(14), boxShadow: DJ.hairline()),
      child: Row(
        children: [
          if (widget.video)
            SizedBox(
              width: 64,
              height: 48,
              child: StripedBox(radius: 10, dark: true, child: Icon(Symbols.play_arrow_rounded, fill: 1, color: DJ.paper, size: 24)),
            )
          else
            IconBtn(_playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, size: 40, bg: DJ.navy, color: DJ.paper, fill: true, onTap: _toggle),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.video) Waveform(progress: _playing ? .5 : 0),
                if (!widget.video) SizedBox(height: 3),
                Text(
                  '${widget.video ? 'Video walkthrough' : 'Voice note'} · 0:${widget.seconds.toString().padLeft(2, '0')}',
                  style: dj(12.5, weight: 600, color: DJ.mute),
                ),
              ],
            ),
          ),
          if (widget.onDelete != null) IconBtn(Symbols.delete_rounded, size: 36, iconSize: 20, color: DJ.mute, onTap: widget.onDelete),
        ],
      ),
    );
  }
}

class Waveform extends StatelessWidget {
  Waveform({super.key, this.progress = 0, this.bars = 28});
  final double progress;
  final int bars;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < bars; i++)
            AnimatedContainer(
              duration: Duration(milliseconds: 300),
              width: 3,
              height: 4 + (sin(i * 1.7)).abs() * 16,
              margin: EdgeInsets.only(right: 2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < bars * progress ? DJ.gold : DJ.faint),
            ),
        ],
      ),
    );
  }
}

/// "We think you need" live suggestions (spec §6.2).
class MatchPanel extends StatelessWidget {
  MatchPanel({super.key, required this.text, required this.currentCat, required this.onUseCategory});
  final String text, currentCat;
  final ValueChanged<String> onUseCategory;

  @override
  Widget build(BuildContext context) {
    final m = matchJob(text);
    return AnimatedSize(
      duration: Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: 20),
        child: m.skills.isEmpty
            ? Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: DJ.paper,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: DJ.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Symbols.auto_awesome_rounded, size: 18, color: DJ.teal),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Describe the job in your own words and we’ll suggest the right artisans, even if it isn’t one of our usual services.',
                        style: dj(13, color: DJ.mute, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )
            : Container(
                padding: EdgeInsets.all(14),
                decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Symbols.auto_awesome_rounded, size: 17, color: DJ.teal),
                        SizedBox(width: 8),
                        Text('WE THINK YOU NEED', style: dj(12, weight: 800, color: DJ.teal, spacing: .08)),
                      ],
                    ),
                    SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < m.skills.length; i++)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: i == 0 ? DJ.navy : DJ.white, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(m.skills[i].name, style: dj(13, weight: 700, color: i == 0 ? DJ.paper : DJ.navy)),
                                if (m.skills[i].pending) ...[
                                  SizedBox(width: 5),
                                  Text('NEW', style: dj(10, weight: 800, color: i == 0 ? DJ.gold : DJ.goldDeep)),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (m.cat != null && m.cat != currentCat)
                      Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Tap(
                          onTap: () => onUseCategory(m.cat!),
                          child: Row(
                            children: [
                              Icon(Symbols.swap_horiz_rounded, size: 17, color: DJ.teal),
                              SizedBox(width: 4),
                              Text('Switch request to ${categoryById(m.cat!).name}', style: dj(13, weight: 700, color: DJ.teal)),
                            ],
                          ),
                        ),
                      ),
                    if (m.pros.isNotEmpty && context.watch<AccountStore>().user == null) ...[
                      SizedBox(height: 14),
                      Text('BEST-MATCHED ARTISANS NEARBY', style: dj(12, weight: 800, color: DJ.teal, spacing: .08)),
                      SizedBox(height: 8),
                      for (final p in m.pros.take(3))
                        Container(
                          margin: EdgeInsets.only(bottom: 8),
                          padding: EdgeInsets.all(10),
                          decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              PersonAvatar(id: p.artisan.id, initials: p.artisan.initials, tone: p.artisan.tone, size: 36),
                              SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(text: p.artisan.name, style: dj(14, weight: 700)),
                                          TextSpan(
                                            text: ' · ${p.artisan.trade}',
                                            style: dj(12.5, color: DJ.mute),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '★ ${p.artisan.rating} · ${p.overlap.map(skillName).join(', ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: dj(12, color: DJ.mute),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Symbols.verified_rounded, size: 18, fill: 1, color: Color(0xFFB07A12)),
                            ],
                          ),
                        ),
                      Text('Your request goes to these artisans first, then to others with matching skills.', style: dj(12, color: DJ.teal)),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _LocOption extends StatelessWidget {
  const _LocOption(this.icon, this.title, this.sub, this.onTap);
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: DjCard(
      onTap: onTap,
      child: Row(
        children: [
          IconTile(icon, size: 42, bg: DJ.tealSoft, fg: DJ.teal),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: dj(15, weight: 750)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.mute)),
              ],
            ),
          ),
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    ),
  );
}
