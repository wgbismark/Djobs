import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

String _money(Object? p) => cedi(((p as num?) ?? 0) / 100);
String _mins(Object? m) {
  final v = (m as num?)?.toInt();
  if (v == null) return '—';
  return '${v ~/ 60}h ${(v % 60).toString().padLeft(2, '0')}m';
}

/// The site's check-in code as a QR, with a ring counting down the minute;
/// it fetches the next code by itself.
class SiteCodeSheet extends StatefulWidget {
  const SiteCodeSheet({super.key, required this.site, required this.name});
  final String site, name;
  @override
  State<SiteCodeSheet> createState() => _SiteCodeSheetState();
}

class _SiteCodeSheetState extends State<SiteCodeSheet> with SingleTickerProviderStateMixin {
  late final DjobsApi _api = context.read<DjobsApi>();
  String? _code, _error;
  int _total = 60;
  late final _ring = AnimationController(vsync: this);
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final r = (await _api.getSiteCode(widget.site))['data'] as Json? ?? {};
      if (!mounted) return;
      final left = ((r['seconds_left'] as num?) ?? 60).toInt().clamp(1, 600);
      setState(() {
        _code = '${r['code']}';
        _error = null;
        _total = left > _total ? left : (_total < 60 ? 60 : _total);
      });
      _ring
        ..duration = Duration(seconds: _total)
        ..value = 1 - left / _total
        ..forward();
      _next?.cancel();
      _next = Timer(Duration(seconds: left), _fetch);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Check-in code', style: djDisplay(24)),
      const SizedBox(height: 4),
      Text('${widget.name} · workers scan or type it when they arrive and leave.', style: dj(13.5, color: DJ.mute, height: 1.4)),
      const SizedBox(height: 18),
      if (_error != null)
        Text(_error!, style: dj(14, color: DJ.red))
      else
        Center(
          child: SizedBox(
            width: 236,
            height: 236,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _ring,
                  builder: (_, _) => CircularProgressIndicator(
                    value: 1 - _ring.value,
                    strokeWidth: 5,
                    strokeCap: StrokeCap.round,
                    color: _ring.value > .8 ? DJ.goldDeep : DJ.teal,
                    backgroundColor: DJ.line,
                    constraints: const BoxConstraints.tightFor(width: 236, height: 236),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .9, end: 1.0).animate(a), child: c)),
                  child: _code == null
                      ? Spinner()
                      : Container(
                          key: ValueKey(_code),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                          child: QrImageView(data: _code!, size: 170, padding: EdgeInsets.zero, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Color(0xFF111113)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Color(0xFF111113))),
                        ),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 14),
      if (_code != null)
        Center(
          child: Roll(
            child: Text(_code!, key: ValueKey(_code), style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 6, color: DJ.navy)),
          ),
        ),
      const SizedBox(height: 4),
      AnimatedBuilder(
        animation: _ring,
        builder: (_, _) => Text('New code in ${((1 - _ring.value) * _total).ceil()}s', textAlign: TextAlign.center, style: dj(12.5, color: DJ.mute)),
      ),
      const SizedBox(height: 16),
      DjButton('Done', onPressed: () => Navigator.pop(context)),
    ],
  );
}

/// One booked shift: who took the places, their timesheets, and cancelling before it starts.
class BusinessShiftScreen extends StatefulWidget {
  const BusinessShiftScreen({super.key, required this.id});
  final String id;
  @override
  State<BusinessShiftScreen> createState() => _BusinessShiftScreenState();
}

class _BusinessShiftScreenState extends State<BusinessShiftScreen> {
  late final DjobsApi _api = context.read<DjobsApi>();
  Json? _s;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _api.getBusinessShift(widget.id);
      if (mounted) setState(() => _s = (r['data'] as Json?) ?? r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _do(Future<Object?> Function() call, String done) async {
    setState(() => _busy = true);
    try {
      await call();
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(done)));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _started {
    final s = _s;
    if (s == null) return true;
    final at = DateTime.tryParse('${s['date']}T${s['start_time']}:00');
    return at == null || DateTime.now().isAfter(at);
  }

  Future<void> _cancel() async {
    final reason = await showDjSheet<String>(context, builder: (_) => const _ReasonSheet(title: 'Cancel this shift?', hint: 'Reason, e.g. event postponed', action: 'Cancel shift'));
    if (reason == null) return;
    await _do(() => _api.cancelShift(widget.id, reason), 'Shift cancelled');
  }

  Future<void> _approve(Json place) async {
    final r = await showDjSheet<(int?, String?)>(context, scroll: true, builder: (_) => _ApproveSheet(place: place));
    if (r == null) return;
    await _do(() => _api.approveTimesheet('${place['id']}', minutes: r.$1, reason: r.$2), 'Timesheet approved');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final places = (s?['places'] as List? ?? const []).whereType<Json>().toList();
    final site = (s?['site'] as Json?) ?? const {};
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: '${s?['label'] ?? 'Shift'}', sub: '${s?['ref'] ?? ''}', onBack: () => Navigator.pop(context)),
            Expanded(
              child: s == null
                  ? Center(child: _error == null ? Spinner() : Text(_error!, style: dj(14, color: DJ.mute)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: DJ.teal,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        children: [
                          Reveal(
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(gradient: DJ.heroGradient, borderRadius: BorderRadius.circular(26)),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 74,
                                    height: 74,
                                    child: TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0, end: ((s['workers'] as num? ?? 0) - (s['places_left'] as num? ?? 0)) / ((s['workers'] as num? ?? 1).clamp(1, 999))),
                                      duration: const Duration(milliseconds: 900),
                                      curve: Curves.easeOutCubic,
                                      builder: (_, v, _) => Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          CircularProgressIndicator(value: v, strokeWidth: 6, strokeCap: StrokeCap.round, color: DJ.gold, backgroundColor: Colors.white12, constraints: const BoxConstraints.tightFor(width: 74, height: 74)),
                                          Text('${(s['workers'] as num? ?? 0) - (s['places_left'] as num? ?? 0)}/${s['workers']}', style: dj(16, weight: 850, color: DJ.cream)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(DateFormat('EEEE d MMM').format(DateTime.parse('${s['date']}')), style: dj(17, weight: 800, color: DJ.cream)),
                                        Text('${s['start_time']} – ${s['end_time']} · ${_mins(s['paid_minutes'])} paid', style: dj(13, color: DJ.cream.withValues(alpha: .75))),
                                        const SizedBox(height: 4),
                                        Text('${site['name'] ?? ''} · ${site['area'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13, color: DJ.cream.withValues(alpha: .75))),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (s['cancelled'] == true) ...[
                            const SizedBox(height: 12),
                            DjCard(color: DJ.redSoft, child: Text('Cancelled: ${s['cancel_reason'] ?? ''}', style: dj(14, color: DJ.red))),
                          ],
                          SectionLabel('Cost'),
                          DjCard(
                            child: Column(
                              children: [
                                MoneyRow('Day rate a worker', _money(s['day_rate'])),
                                MoneyRow('Workers', '${s['workers']}'),
                                MoneyRow('D-JOBS fee', '${((s['fee_bps'] as num? ?? 0) / 100).toStringAsFixed(1)}%'),
                                if (s['po_number'] != null) MoneyRow('PO number', '${s['po_number']}'),
                                if (s['cost_centre'] != null) MoneyRow('Cost centre', '${s['cost_centre']}'),
                              ],
                            ),
                          ),
                          if (s['notes'] != null) ...[SectionLabel('Notes'), DjCard(child: Text('${s['notes']}', style: dj(14, height: 1.45)))],
                          SectionLabel('Workers', trailing: site['id'] == null ? null : Tap(
                            onTap: () => showDjSheet<void>(context, builder: (_) => SiteCodeSheet(site: '${site['id']}', name: '${site['name']}')),
                            child: Row(children: [Icon(Symbols.qr_code_2_rounded, size: 17, color: DJ.teal), const SizedBox(width: 4), Text('Site code', style: dj(13.5, weight: 800, color: DJ.teal))]),
                          )),
                          if (places.isEmpty)
                            DjCard(child: Text(s['favourites_until'] != null ? 'Your favourite workers see it first, then everyone nearby.' : 'Waiting for workers to take the places.', style: dj(13.5, color: DJ.mute)))
                          else
                            for (final (i, p) in places.indexed)
                              Reveal(
                                index: i,
                                child: _PlaceCard(
                                  place: p,
                                  busy: _busy,
                                  onApprove: () => _approve(p),
                                  onRate: (v) => _do(() => _api.rateShiftWorker('${p['id']}', v), 'Thanks for rating'),
                                  onFavourite: (p['worker'] as Json?)?['id'] == null ? null : () => _do(() => _api.addFavouriteWorker('${(p['worker'] as Json)['id']}'), 'Added to favourites'),
                                ),
                              ),
                        ],
                      ),
                    ),
            ),
            if (s != null && s['cancelled'] != true && !_started)
              FooterBar(child: DjButton('Cancel shift', variant: BtnVariant.secondary, onPressed: _busy ? null : _cancel)),
          ],
        ),
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place, required this.busy, required this.onApprove, required this.onRate, this.onFavourite});
  final Json place;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback? onFavourite;
  final ValueChanged<int> onRate;

  @override
  Widget build(BuildContext context) {
    final w = (place['worker'] as Json?) ?? const {};
    final status = '${place['status']}';
    final name = '${w['name'] ?? 'Worker'}';
    final t = DateFormat('HH:mm');
    final inAt = DateTime.tryParse('${place['checked_in_at']}')?.toLocal();
    final outAt = DateTime.tryParse('${place['checked_out_at']}')?.toLocal();
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(id: '${w['id']}', initials: name.split(' ').take(2).map((x) => x.isEmpty ? '' : x[0]).join(), size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: dj(15, weight: 750)),
                    Text(
                      [if (w['rating'] != null) '★ ${(w['rating'] as num).toStringAsFixed(1)}', if (w['registry_id'] != null) '${w['registry_id']}'].join(' · '),
                      style: dj(12, color: DJ.mute),
                    ),
                  ],
                ),
              ),
              Pill(status.replaceAll('_', ' '), tone: switch (status) {
                'approved' || 'paid' => PillTone.teal,
                'disputed' || 'missed' || 'cancelled' => PillTone.red,
                _ => PillTone.gold,
              }),
            ],
          ),
          if (inAt != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Symbols.login_rounded, size: 16, color: DJ.teal),
                Text(' ${t.format(inAt)}', style: dj(13, weight: 650)),
                const SizedBox(width: 14),
                if (outAt != null) ...[Icon(Symbols.logout_rounded, size: 16, color: DJ.goldDeep), Text(' ${t.format(outAt)}', style: dj(13, weight: 650))],
                const Spacer(),
                Text(_mins(place['approved_minutes'] ?? place['worked_minutes']), style: dj(13, weight: 750)),
              ],
            ),
          ],
          if (status == 'disputed') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Disputed: ${place['dispute_reason'] ?? ''}', style: dj(12.5, color: DJ.red))),
          if (status == 'submitted') ...[
            const SizedBox(height: 10),
            DjButton('Check & approve hours', height: 42, onPressed: busy ? null : onApprove),
          ],
          if ((status == 'approved' || status == 'paid') && place['worker_rating'] == null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Stars(value: 0, size: 26, onChanged: busy ? null : onRate),
                const Spacer(),
                if (onFavourite != null) Tap(onTap: busy ? null : onFavourite, child: Row(children: [Icon(Symbols.favorite_rounded, size: 17, color: DJ.red, fill: 1), const SizedBox(width: 4), Text('Favourite', style: dj(13, weight: 750))])),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ApproveSheet extends StatefulWidget {
  const _ApproveSheet({required this.place});
  final Json place;
  @override
  State<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends State<_ApproveSheet> {
  late final int _worked = (widget.place['worked_minutes'] as num? ?? 0).toInt();
  late int _m = _worked;
  final _why = TextEditingController();
  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final changed = _m != _worked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Approve the hours', style: djDisplay(24)),
        const SizedBox(height: 6),
        Text('They checked in and out for ${_mins(_worked)}. Change it only if that isn’t right.', style: dj(13.5, color: DJ.mute, height: 1.45)),
        const SizedBox(height: 18),
        Row(
          children: [
            IconBtn(Symbols.remove_rounded, onTap: _m >= 15 ? () => setState(() => _m -= 15) : null),
            Expanded(child: Center(child: Roll(child: Text(_mins(_m), key: ValueKey(_m), style: djDisplay(30, color: changed ? DJ.goldDeep : DJ.navy))))),
            IconBtn(Symbols.add_rounded, onTap: () => setState(() => _m += 15)),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          child: changed
              ? Padding(padding: const EdgeInsets.only(top: 14), child: DjInput(controller: _why, hint: 'Why are you changing the hours?', onChanged: (_) => setState(() {})))
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 16),
        DjButton(
          changed ? 'Approve ${_mins(_m)}' : 'Approve',
          onPressed: changed && _why.text.trim().length < 3 ? null : () => Navigator.pop(context, (changed ? _m : null, changed ? _why.text.trim() : null)),
        ),
      ],
    );
  }
}

class _ReasonSheet extends StatefulWidget {
  const _ReasonSheet({required this.title, required this.hint, required this.action});
  final String title, hint, action;
  @override
  State<_ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<_ReasonSheet> {
  final _t = TextEditingController();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title, style: djDisplay(22)),
      const SizedBox(height: 14),
      DjInput(controller: _t, hint: widget.hint, maxLines: 3, minLines: 2, onChanged: (_) => setState(() {})),
      const SizedBox(height: 14),
      DjButton(widget.action, variant: BtnVariant.danger, onPressed: _t.text.trim().length > 2 ? () => Navigator.pop(context, _t.text.trim()) : null),
    ],
  );
}
