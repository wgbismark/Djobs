import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// How the artisan picks a partner manager when registering.
enum PartnerMode { unset, code, list, none }

/// A partner manager's code: 2 letters (region), 3 letters (district), 4 numbers and
/// a check number, e.g. GA-ADE-0001-6.
const partnerCodeExample = 'GA-ADE-0001-6';
final _codeRe = RegExp(r'^[A-Z]{2}-[A-Z]{3}-\d{4}-\d$');
bool partnerCodeOk(String s) => _codeRe.hasMatch(s.trim().toUpperCase());

/// What goes with POST /artisans/register: partner_code, or pm_account_id, or neither.
class PartnerChoice {
  const PartnerChoice({this.mode = PartnerMode.unset, this.code = '', this.chosen, this.codeRefused = false});
  final PartnerMode mode;
  final String code;
  final Map<String, dynamic>? chosen;

  /// The server said this code isn't right.
  final bool codeRefused;

  bool get ready => switch (mode) {
    PartnerMode.code => partnerCodeOk(code) && !codeRefused,
    PartnerMode.list => chosen != null && '${chosen!['pm_account_id'] ?? ''}'.isNotEmpty,
    PartnerMode.none => true,
    PartnerMode.unset => false,
  };

  String get missing => switch (mode) {
    PartnerMode.unset => 'Choose: I have a code, I don’t have a code, or continue without a partner manager.',
    PartnerMode.code => codeRefused ? 'Check the partner manager code.' : 'Type the full code, like $partnerCodeExample.',
    PartnerMode.list => 'Pick a partner manager from the list, or continue without one.',
    PartnerMode.none => '',
  };

  /// Never both.
  Map<String, dynamic> get body => switch (mode) {
    PartnerMode.code when ready => {'partner_code': code.trim().toUpperCase()},
    PartnerMode.list when ready => {'pm_account_id': chosen!['pm_account_id']},
    _ => const {},
  };

  PartnerChoice copy({PartnerMode? mode, String? code, Map<String, dynamic>? chosen, bool clearChosen = false, bool? codeRefused}) => PartnerChoice(
    mode: mode ?? this.mode,
    code: code ?? this.code,
    chosen: clearChosen ? null : (chosen ?? this.chosen),
    codeRefused: codeRefused ?? this.codeRefused,
  );
}

/// Types the code for them: capitals, the dashes in the right places, letters only
/// where letters go and numbers only where numbers go.
class PartnerCodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final raw = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final out = StringBuffer();
    var slot = 0;
    for (final ch in raw.split('')) {
      if (slot >= 10) break;
      final letter = RegExp('[A-Z]').hasMatch(ch);
      if (slot < 5 ? !letter : letter) continue;
      if (slot == 2 || slot == 5 || slot == 9) out.write('-');
      out.write(ch);
      slot++;
    }
    final t = out.toString();
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

String _distance(Object? m) {
  final d = m is num ? m.toDouble() : double.tryParse('${m ?? ''}');
  if (d == null) return '';
  if (d < 1000) return '${((d / 50).round() * 50).clamp(50, 999)} m away';
  return '${(d / 1000).toStringAsFixed(d < 10000 ? 1 : 0)} km away';
}

String _s(Object? v) => v is Map ? '${v['name'] ?? v['code'] ?? ''}'.trim() : '${v ?? ''}'.trim();

/// "Your partner manager": I have a code / I don't have a code / continue without one.
class PartnerManagerStep extends StatefulWidget {
  const PartnerManagerStep({
    super.key,
    required this.choice,
    required this.onChanged,
    this.lat,
    this.lng,
    this.district,
    this.showMissing = false,
    this.onYouAreAPartnerManager,
    this.enabled = true,
  });
  final PartnerChoice choice;
  final ValueChanged<PartnerChoice> onChanged;
  final double? lat, lng;
  final String? district;
  final bool showMissing, enabled;

  /// The signed-in number belongs to a partner manager (show the notice once).
  final void Function(Map<String, dynamic> notice)? onYouAreAPartnerManager;

  @override
  State<PartnerManagerStep> createState() => _PartnerManagerStepState();
}

class _PartnerManagerStepState extends State<PartnerManagerStep> {
  late final _code = TextEditingController(text: widget.choice.code);
  final _search = TextEditingController();
  Timer? _debounce, _codeDebounce;

  List<Map<String, dynamic>>? _list;
  bool _loading = false, _more = false;
  int _limit = 4;
  String? _listError;
  int _ask = 0;

  bool _checking = false;
  Map<String, dynamic>? _owner;
  String? _codeError, _codeNote;
  String _checked = '';

  PartnerChoice get _c => widget.choice;

  @override
  void initState() {
    super.initState();
    if (_c.mode == PartnerMode.list) _load();
    if (partnerCodeOk(_c.code)) _checkCode();
  }

  @override
  void didUpdateWidget(PartnerManagerStep old) {
    super.didUpdateWidget(old);
    final moved = old.lat != widget.lat || old.lng != widget.lng || old.district != widget.district;
    if (moved && _c.mode == PartnerMode.list) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _codeDebounce?.cancel();
    _code.dispose();
    _search.dispose();
    super.dispose();
  }

  void _set(PartnerChoice c) {
    HapticFeedback.selectionClick();
    widget.onChanged(c);
  }

  void _mode(PartnerMode m) {
    if (!widget.enabled) return;
    // Tapping the chosen one again un-chooses it.
    final next = _c.mode == m ? PartnerMode.unset : m;
    _set(_c.copy(mode: next));
    if (next == PartnerMode.list && _list == null) _load();
  }

  Future<void> _load({bool more = false}) async {
    final DjobsApi api;
    try {
      api = context.read<DjobsApi>();
    } on ProviderNotFoundException {
      return;
    }
    final ask = ++_ask;
    if (more) _limit = (_limit + 6).clamp(4, 20);
    setState(() {
      _loading = true;
      _listError = null;
    });
    try {
      final r = await api
          .nearbyPartnerManagers(lat: widget.lat, lng: widget.lng, district: widget.district, search: _search.text, limit: _limit)
          .timeout(const Duration(seconds: 25));
      if (!mounted || ask != _ask) return; // an older answer: the newer search wins
      final rows = [
        for (final x in (r['data'] is List ? r['data'] as List : (r['data'] is Map && (r['data'] as Map)['data'] is List ? (r['data'] as Map)['data'] as List : const [])))
          if (x is Map) Map<String, dynamic>.from(x),
      ];
      setState(() {
        _list = rows;
        _more = rows.length >= _limit && _limit < 20;
        _loading = false;
      });
      // The chosen one fell out of a new search: it stays chosen, shown on top.
      final pm = r['you_are_a_partner_manager'] ?? (r['data'] is Map ? (r['data'] as Map)['you_are_a_partner_manager'] : null);
      if (pm is Map && pm.isNotEmpty) widget.onYouAreAPartnerManager?.call(Map<String, dynamic>.from(pm));
    } on ApiException catch (e) {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        _listError = e.offline
            ? 'No connection. Check your data, then try again.'
            : e.fields['search']?.firstOrNull ?? (e.message.isEmpty ? 'Couldn’t load partner managers. Try again.' : e.message);
      });
    } on TimeoutException {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        _listError = 'D-JOBS is taking too long to answer. Try again.';
      });
    } catch (_) {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        _listError = 'Couldn’t load partner managers. Try again.';
      });
    }
  }

  void _searchChanged(String t) {
    _debounce?.cancel();
    final q = t.trim();
    if (q.isNotEmpty && q.length < 3) return setState(() {});
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _limit = 4;
      _load();
    });
    setState(() {});
  }

  void _codeChanged(String t) {
    setState(() {
      _owner = null;
      _codeError = null;
      _codeNote = null;
    });
    widget.onChanged(_c.copy(code: t, codeRefused: false));
    _codeDebounce?.cancel();
    if (partnerCodeOk(t)) {
      HapticFeedback.lightImpact();
      _codeDebounce = Timer(const Duration(milliseconds: 350), _checkCode);
    }
  }

  /// Whose code it is (POST /artisans/partner-code). If the check isn't available,
  /// the code still goes with the registration and D-JOBS checks it there.
  Future<void> _checkCode() async {
    final code = _code.text.trim().toUpperCase();
    if (!partnerCodeOk(code) || code == _checked || _checking) return;
    final DjobsApi api;
    try {
      api = context.read<DjobsApi>();
    } on ProviderNotFoundException {
      return;
    }
    setState(() => _checking = true);
    try {
      final r = await api.checkPartnerCode(code).timeout(const Duration(seconds: 20));
      if (!mounted || _code.text.trim().toUpperCase() != code) return;
      final d = r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : null;
      setState(() {
        _checked = code;
        _owner = d;
        _codeNote = d == null ? 'We’ll check this code when you send your registration.' : null;
      });
    } on ApiException catch (e) {
      if (!mounted || _code.text.trim().toUpperCase() != code) return;
      final refused = e.status == 422 || (e.status == 404 && e.fields.isNotEmpty);
      setState(() {
        _checked = code;
        if (e.status == 429) {
          _checked = '';
          _codeNote = 'Too many tries. Wait a minute; the code is still kept.';
        } else if (refused) {
          _codeError = e.fields['partner_code']?.firstOrNull ?? e.message;
        } else {
          _codeNote = e.offline ? 'No connection: we’ll check the code when you send.' : 'We’ll check this code when you send your registration.';
        }
      });
      if (refused) widget.onChanged(_c.copy(code: code, codeRefused: true));
    } on TimeoutException {
      if (mounted) setState(() => _codeNote = 'We’ll check this code when you send your registration.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final missing = widget.showMissing && !c.ready;
    return DjCard(
      border: missing ? DJ.red : (c.ready ? DJ.teal : null),
      borderWidth: missing || c.ready ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(Symbols.handshake_rounded, size: 46, radius: 14, bg: DJ.goldSoft, fg: DJ.goldDeep),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your partner manager', style: dj(15.5, weight: 800)),
                    Text('They help you get started. D-JOBS approves your registration.', style: dj(12.5, color: DJ.mute, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Do you have a partner manager’s code?', style: dj(14, weight: 750)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ModeTile(
                  icon: Symbols.key_rounded,
                  title: 'I have a code',
                  sub: 'From a partner manager',
                  on: c.mode == PartnerMode.code,
                  onTap: () => _mode(PartnerMode.code),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeTile(
                  icon: Symbols.person_search_rounded,
                  title: 'I don’t have a code',
                  sub: 'Choose one near you',
                  on: c.mode == PartnerMode.list,
                  onTap: () => _mode(PartnerMode.list),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: Duration(milliseconds: calm(context) ? 0 : 320),
            curve: DJ.sheetCurve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: calm(context) ? 0 : 260),
              transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
              child: switch (c.mode) {
                PartnerMode.code => KeyedSubtree(key: const ValueKey('code'), child: _codeBox()),
                PartnerMode.list => KeyedSubtree(key: const ValueKey('list'), child: _listBox()),
                _ => const SizedBox(width: double.infinity, key: ValueKey('none')),
              },
            ),
          ),
          const SizedBox(height: 12),
          _NoneTile(on: c.mode == PartnerMode.none, onTap: () => _mode(PartnerMode.none)),
          if (missing)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Symbols.error_rounded, size: 16, color: DJ.red, fill: 1),
                  const SizedBox(width: 6),
                  Expanded(child: Text(c.missing, style: dj(12.5, color: DJ.red, weight: 650, height: 1.35))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _codeBox() {
    final typed = _code.text;
    final ok = partnerCodeOk(typed);
    final mono = djMono(19, weight: 700);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: DJ.sand.withValues(alpha: .5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _codeError != null ? DJ.red : (ok ? DJ.teal : DJ.line), width: 1.5),
            ),
            child: Row(
              children: [
                Icon(Symbols.key_rounded, color: ok ? DJ.teal : DJ.mute, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      // The rest of the pattern, faint, right after what's typed.
                      IgnorePointer(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: typed, style: mono.copyWith(color: Colors.transparent)),
                              TextSpan(
                                text: typed.length < partnerCodeExample.length ? partnerCodeExample.substring(typed.length) : '',
                                style: mono.copyWith(color: DJ.faint),
                              ),
                            ],
                          ),
                          maxLines: 1,
                        ),
                      ),
                      TextField(
                        controller: _code,
                        enabled: widget.enabled,
                        style: mono.copyWith(color: DJ.navy),
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.visiblePassword,
                        inputFormatters: [PartnerCodeFormatter()],
                        decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 12)),
                        onChanged: _codeChanged,
                      ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _checking
                      ? Spinner(key: const ValueKey('c'), size: 18, color: DJ.teal)
                      : ok && _codeError == null
                      ? PopIn(key: const ValueKey('ok'), child: Icon(Symbols.check_circle_rounded, fill: 1, color: DJ.teal, size: 22))
                      : typed.isNotEmpty
                      ? IconButton(
                          key: const ValueKey('x'),
                          tooltip: 'Clear',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _code.clear();
                            _codeChanged('');
                          },
                          icon: Icon(Symbols.close_rounded, size: 18, color: DJ.mute),
                        )
                      : const SizedBox(key: ValueKey('e')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Example: $partnerCodeExample. Region (2 letters), district (3 letters), then 4 numbers and 1 last number. The dashes are added for you.',
            style: dj(12, color: DJ.mute, height: 1.4),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: _codeError != null
                ? _Note(key: ValueKey('e$_codeError'), icon: Symbols.error_rounded, text: _codeError!, tone: DJ.red, bg: DJ.redSoft)
                : _owner != null
                ? _Note(
                    key: const ValueKey('owner'),
                    icon: Symbols.verified_rounded,
                    text: [_s(_owner!['business_name']), _s(_owner!['name']), _s(_owner!['district'])].where((x) => x.isNotEmpty).join(' · '),
                    tone: DJ.teal,
                    bg: DJ.tealSoft,
                  )
                : _codeNote != null
                ? _Note(key: ValueKey('n$_codeNote'), icon: Symbols.info_rounded, text: _codeNote!, tone: DJ.goldInk, bg: DJ.goldSoft)
                : const SizedBox(width: double.infinity, key: ValueKey('none')),
          ),
        ],
      ),
    );
  }

  Widget _listBox() {
    final rows = _list;
    final chosen = _c.chosen;
    final q = _search.text.trim();
    final shown = [
      if (chosen != null && !(rows ?? const []).any((r) => '${r['pm_account_id']}' == '${chosen['pm_account_id']}')) chosen,
      ...?rows,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjInput(
            controller: _search,
            hint: 'Search by name, business, district or code',
            prefixIcon: Symbols.search_rounded,
            onChanged: _searchChanged,
          ),
          if (q.isNotEmpty && q.length < 3)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Type at least 3 letters to search.', style: dj(12, color: DJ.mute))),
          const SizedBox(height: 10),
          Text(
            widget.lat == null ? 'Tip: tap “Use my current location” to see the closest ones first.' : 'Nearest first. Tap one to choose it; tap again to unchoose.',
            style: dj(12, color: DJ.mute, height: 1.35),
          ),
          const SizedBox(height: 10),
          if (_loading && shown.isEmpty)
            for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(bottom: 10), child: Shimmer(height: 92, radius: 18))
          else if (_listError != null && shown.isEmpty)
            _Note(icon: Symbols.wifi_off_rounded, text: _listError!, tone: DJ.red, bg: DJ.redSoft, action: ('Try again', _load))
          else if (rows != null && shown.isEmpty)
            _Note(
              icon: Symbols.person_off_rounded,
              text: q.length >= 3
                  ? 'No partner manager matches “$q”. Try another name, district or code, or continue without one.'
                  : 'No partner managers found near you yet. Search by name or district, or continue without one.',
              tone: DJ.goldInk,
              bg: DJ.goldSoft,
            )
          else ...[
            for (final (i, pm) in shown.indexed)
              Rise(
                key: ValueKey('pm-${pm['pm_account_id']}'),
                index: i.clamp(0, 6),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PmCard(
                    pm: pm,
                    on: chosen != null && '${chosen['pm_account_id']}' == '${pm['pm_account_id']}',
                    onTap: !widget.enabled
                        ? null
                        : () {
                            final on = chosen != null && '${chosen['pm_account_id']}' == '${pm['pm_account_id']}';
                            _set(on ? _c.copy(clearChosen: true) : _c.copy(chosen: pm));
                          },
                  ),
                ),
              ),
            if (_listError != null) _Note(icon: Symbols.wifi_off_rounded, text: _listError!, tone: DJ.red, bg: DJ.redSoft, action: ('Try again', _load)),
            if (_more || (_loading && shown.isNotEmpty))
              DjButton(
                _loading ? 'Loading…' : 'Show more',
                variant: BtnVariant.ghost,
                height: 44,
                loading: _loading,
                icon: Symbols.expand_more_rounded,
                onPressed: _loading ? null : () => _load(more: true),
              ),
          ],
        ],
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.icon, required this.title, required this.sub, required this.on, required this.onTap});
  final IconData icon;
  final String title, sub;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(minHeight: 112),
        decoration: BoxDecoration(
          color: on ? DJ.tealSoft : DJ.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? DJ.teal : DJ.line, width: on ? 2 : 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: on ? DJ.teal : DJ.sand, shape: BoxShape.circle),
                  child: Icon(icon, size: 20, color: on ? Colors.white : DJ.navy, fill: on ? 1 : 0),
                ),
                const Spacer(),
                AnimatedScale(
                  scale: on ? 1 : 0,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: Icon(Symbols.check_circle_rounded, fill: 1, color: DJ.teal, size: 22),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(title, style: dj(14, weight: 800)),
            Text(sub, style: dj(12, color: DJ.mute)),
          ],
        ),
      ),
    ),
  );
}

class _NoneTile extends StatelessWidget {
  const _NoneTile({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: on ? DJ.tealSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? DJ.teal : DJ.line, width: on ? 2 : 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Icon(
              on ? Symbols.check_box_rounded : Symbols.check_box_outline_blank_rounded,
              key: ValueKey(on),
              fill: on ? 1 : 0,
              color: on ? DJ.teal : DJ.mute,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Continue without a partner manager', style: dj(14, weight: 750)),
                const SizedBox(height: 2),
                Text('D-JOBS supports you directly. You can still register from anywhere in Ghana.', style: dj(12, color: DJ.mute, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _PmCard extends StatelessWidget {
  const _PmCard({required this.pm, required this.on, required this.onTap});
  final Map<String, dynamic> pm;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final business = _s(pm['business_name']), name = _s(pm['name']);
    final title = business.isNotEmpty ? business : (name.isNotEmpty ? name : 'Partner manager');
    final initials = title.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final district = _s(pm['district']), area = _s(pm['area']), code = _s(pm['account_code']);
    final far = _distance(pm['distance_m']);
    return Semantics(
      button: true,
      selected: on,
      label: '$title${far.isEmpty ? '' : ', $far'}',
      child: Tap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: on ? DJ.tealSoft : DJ.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? DJ.teal : DJ.line, width: on ? 2 : 1.2),
            boxShadow: on ? DJ.liftSm() : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? DJ.teal : DJ.goldSoft, shape: BoxShape.circle),
                child: on
                    ? const Icon(Symbols.check_rounded, color: Colors.white, size: 24, weight: 700)
                    : Text(initials.isEmpty ? 'PM' : initials, style: dj(15, weight: 850, color: DJ.goldDeep)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(15, weight: 800)),
                    if (business.isNotEmpty && name.isNotEmpty) Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13, color: DJ.mute)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (code.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(8)),
                            child: Text(code, style: djMono(11.5, color: DJ.navy)),
                          ),
                        if (district.isNotEmpty) Text(district, style: dj(12, weight: 650, color: DJ.navy)),
                      ],
                    ),
                    if (area.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Symbols.location_on_rounded, size: 15, color: DJ.mute),
                          const SizedBox(width: 4),
                          Expanded(child: Text(area, maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(12, color: DJ.mute, height: 1.3))),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (far.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: on ? DJ.teal : DJ.goldSoft, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.near_me_rounded, size: 13, color: on ? Colors.white : DJ.goldInk, fill: 1),
                      const SizedBox(width: 3),
                      Text(far.replaceAll(' away', ''), style: dj(11.5, weight: 800, color: on ? Colors.white : DJ.goldInk)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, required this.tone, required this.bg, this.action});
  final IconData icon;
  final String text;
  final Color tone, bg;
  final (String, VoidCallback)? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: tone, fill: 1),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: dj(13, weight: 650, color: tone, height: 1.4))),
          if (action != null)
            Tap(
              onTap: action!.$2,
              child: Padding(padding: const EdgeInsets.only(left: 8), child: Text(action!.$1, style: dj(13, weight: 800, color: tone))),
            ),
        ],
      ),
    ),
  );
}
