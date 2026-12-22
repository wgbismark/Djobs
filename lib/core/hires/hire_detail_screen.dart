import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/payments/pay_sheet.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// One hire, end to end, for either side:
/// the customer pays periods, marks days, answers requests, ends and reviews;
/// the worker accepts, checks in daily, asks for leave and sees what they earn.
class HireDetailScreen extends StatefulWidget {
  const HireDetailScreen({super.key, required this.id, required this.worker});
  final String id;

  /// true for the worker's view, false for the customer's.
  final bool worker;

  @override
  State<HireDetailScreen> createState() => _HireDetailScreenState();
}

const _steps = ['offered', 'accepted', 'trial', 'active', 'ended'];
final _day = DateFormat('EEE d');
final _date = DateFormat('d MMM');
String _money(Object? p) => cedi(((p as num?) ?? 0) / 100);
String _wd(int d) =>
    const ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.clamp(1, 7)];

class _HireDetailScreenState extends State<HireDetailScreen> {
  late final DjobsApi _api = context.read<DjobsApi>();
  Json? _h;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _api.getHire(widget.id);
      if (mounted) setState(() => _h = (r['data'] as Json?) ?? r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Runs a change, shows its error (if any) and reloads.
  Future<void> _do(Future<Object?> Function() call, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await call();
      await _load();
      if (done != null && mounted) _toast(done);
    } on ApiException catch (e) {
      if (mounted) _toast(e.message, bad: true);
    } catch (e) {
      if (mounted) _toast('$e', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m, {bool bad = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: bad ? DJ.red : null,
          content: Text(m),
        ),
      );

  String get _status => '${_h?['status'] ?? ''}';

  // ── customer actions ──
  Future<void> _pay() => _do(() async {
    final q = (await _api.quoteHire(widget.id))['data'] as Json? ?? {};
    final amount = (q['amount'] as num?)?.toInt() ?? 0;
    final credit = (q['credit'] as num?)?.toInt() ?? 0;
    final periods = (q['periods'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    final what = periods.isEmpty
        ? null
        : periods.first['trial'] == true
        ? 'The trial day, ${_date.format(DateTime.parse('${periods.first['from']}'))}.'
        : '${periods.length == 1 ? 'Next period' : '${periods.length} periods'}: ${_date.format(DateTime.parse('${periods.first['from']}'))} – ${_date.format(DateTime.parse('${periods.last['to']}'))}.${credit > 0 ? ' ${_money(credit)} credit for days not worked is taken off.' : ''}';
    if (!mounted) return null;
    if (amount <= 0) {
      // Fully covered by days not worked: nothing to prompt.
      final r = await _api.payHire(
        widget.id,
        Wallet('mtn', context.read<AccountStore>().phone),
        key: ApiClient.newKey(),
      );
      return r;
    }
    final w = await pickWallet(
      context,
      amount: amount,
      title: 'Pay ahead for your hire',
      note: what,
    );
    if (w == null || !mounted) return null;
    if (!mounted) return null;
    // Same key if a request times out; a new one only when the customer tries again.
    return runPayment(context, (key) => _api.payHire(widget.id, w, key: key));
  });

  Future<void> _markDay(Json d) async {
    final present = d['status'] != 'present';
    String? reason;
    if (!present && d['checked_in_at'] != null) {
      reason = await _ask(
        'Why didn’t they work this day?',
        hint: 'e.g. Checked in but left at 9am',
      );
      if (reason == null) return;
    }
    await _do(
      () => _api.correctHireDay(
        widget.id,
        '${d['date']}',
        present,
        reason: reason,
      ),
      done: present ? 'Marked as worked' : 'Marked as not worked',
    );
  }

  Future<void> _end() async {
    final r = await showDjSheet<(String, bool, bool)>(
      context,
      scroll: true,
      builder: (_) => _EndForm(worker: widget.worker, canReplace: _within30),
    );
    if (r == null) return;
    await _do(
      () => _api.endHire(
        widget.id,
        r.$1,
        workNotice: widget.worker ? null : r.$2,
        replace: widget.worker ? null : r.$3,
      ),
      done: 'Notice given',
    );
  }

  bool get _within30 {
    final s = DateTime.tryParse('${_h?['starts_on']}');
    return s != null && DateTime.now().difference(s).inDays <= 30;
  }

  Future<void> _review() async {
    final r = await showDjSheet<(int, String)>(
      context,
      builder: (_) => const _ReviewForm(),
    );
    if (r == null) return;
    await _do(
      () => _api.reviewHire(widget.id, r.$1, note: r.$2.isEmpty ? null : r.$2),
      done: 'Thanks for the review',
    );
  }

  // ── worker actions ──
  Future<void> _checkIn() => _do(() async {
    final here = await currentSpot();
    return _api.checkInHire(widget.id, here.latitude, here.longitude);
  }, done: 'Checked in — have a good day');

  Future<void> _decline() async {
    final reason = await _ask(
      'Decline this offer?',
      hint: 'Reason (optional)',
      optional: true,
    );
    if (reason == null) return;
    await _do(
      () => _api.declineHire(widget.id, reason: reason.isEmpty ? null : reason),
      done: 'Offer declined',
    );
  }

  Future<void> _cancel() async {
    final reason = await _ask('Call this hire off?', hint: 'Tell them why');
    if (reason == null) return;
    await _do(
      () => _api.cancelHire(widget.id, reason),
      done: 'Hire called off',
    );
  }

  Future<void> _request() async {
    final r = await showDjSheet<(String, Json)>(
      context,
      scroll: true,
      builder: (_) => _RequestForm(worker: widget.worker),
    );
    if (r == null) return;
    await _do(
      () => _api.askHireRequest(widget.id, r.$1, details: r.$2),
      done: 'Request sent',
    );
  }

  Future<String?> _ask(
    String title, {
    required String hint,
    bool optional = false,
  }) => showDjSheet<String>(
    context,
    builder: (_) => _TextAsk(title: title, hint: hint, optional: optional),
  );

  @override
  Widget build(BuildContext context) {
    final h = _h;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: '${h?['label'] ?? 'Hire'}',
              sub: '${h?['ref'] ?? ''}',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: h == null
                  ? Center(
                      child: _error == null
                          ? Spinner()
                          : Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: dj(14, color: DJ.mute),
                                  ),
                                  const SizedBox(height: 12),
                                  DjButton(
                                    'Try again',
                                    expand: false,
                                    onPressed: () {
                                      setState(() => _error = null);
                                      _load();
                                    },
                                  ),
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(
                      color: DJ.teal,
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        children: [
                          Reveal(
                            child: _Hero(h: h, worker: widget.worker),
                          ),
                          const SizedBox(height: 14),
                          Reveal(index: 1, child: _Stepper(status: _status)),
                          SectionLabel('Schedule'),
                          Reveal(
                            index: 2,
                            child: _Schedule(h: h, worker: widget.worker),
                          ),
                          if ((h['days'] as List? ?? const []).isNotEmpty) ...[
                            SectionLabel(
                              widget.worker ? 'Your days' : 'Days',
                              trailing: widget.worker
                                  ? null
                                  : Text(
                                      'Tap a day to correct it',
                                      style: dj(12, color: DJ.mute),
                                    ),
                            ),
                            Reveal(
                              index: 3,
                              child: _Days(
                                days: (h['days'] as List)
                                    .whereType<Json>()
                                    .toList(),
                                onTap: widget.worker || _busy ? null : _markDay,
                              ),
                            ),
                          ],
                          SectionLabel(
                            widget.worker ? 'What you earn' : 'Money',
                          ),
                          Reveal(
                            index: 4,
                            child: _Money(h: h, worker: widget.worker),
                          ),
                          _Requests(
                            requests: (h['requests'] as List? ?? const [])
                                .whereType<Json>()
                                .toList(),
                            me: widget.worker ? 'worker' : 'customer',
                            busy: _busy,
                            onAnswer: (id, ok) => _do(
                              () => _api.answerHireRequest(widget.id, id, ok),
                              done: ok ? 'Approved' : 'Declined',
                            ),
                            onAsk:
                                const [
                                  'accepted',
                                  'trial',
                                  'active',
                                ].contains(_status)
                                ? _request
                                : null,
                          ),
                          if (h['rating'] != null) ...[
                            SectionLabel('Review'),
                            DjCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Stars(value: h['rating'] as num),
                                  if (h['review'] != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      '${h['review']}',
                                      style: dj(14, height: 1.45),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          if (h['end_reason'] != null) ...[
                            SectionLabel('Ended'),
                            DjCard(
                              child: Text(
                                'By the ${h['ended_by'] ?? '—'}: ${h['end_reason']}',
                                style: dj(14, height: 1.45),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
            if (h != null) FooterBar(child: _actions(h)),
          ],
        ),
      ),
    );
  }

  Widget _actions(Json h) {
    final s = _status;
    final unpaid = h['funded_until'] == null;
    Widget row(List<Widget> c) => Row(
      children: [
        for (final (i, w) in c.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: w),
        ],
      ],
    );
    if (widget.worker) {
      if (s == 'offered') {
        return row([
          DjButton(
            'Decline',
            variant: BtnVariant.secondary,
            onPressed: _busy ? null : _decline,
          ),
          DjButton(
            'Accept',
            icon: Symbols.handshake_rounded,
            loading: _busy,
            onPressed: () => _do(
              () => _api.acceptHire(widget.id),
              done: 'Accepted — the customer pays ahead next',
            ),
          ),
        ]);
      }
      if (s == 'accepted' && unpaid)
        return DjButton(
          'Call it off',
          variant: BtnVariant.secondary,
          onPressed: _busy ? null : _cancel,
        );
      if (s == 'trial' || s == 'active') {
        final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
        final todayDay = (h['days'] as List? ?? const [])
            .whereType<Json>()
            .where((d) => d['date'] == today)
            .firstOrNull;
        final inToday = todayDay?['checked_in_at'] != null;
        return row([
          DjButton(
            'Give notice',
            variant: BtnVariant.secondary,
            onPressed: _busy ? null : _end,
          ),
          DjButton(
            inToday ? 'Checked in today' : 'Check in',
            icon: inToday
                ? Symbols.check_rounded
                : Symbols.where_to_vote_rounded,
            loading: _busy,
            onPressed: inToday || todayDay == null ? null : _checkIn,
          ),
        ]);
      }
      return DjButton(
        'Back',
        variant: BtnVariant.ghost,
        onPressed: () => Navigator.pop(context),
      );
    }
    if (s == 'offered') {
      return DjButton(
        'Cancel the offer',
        variant: BtnVariant.secondary,
        onPressed: _busy ? null : _cancel,
      );
    }
    if (s == 'accepted' || s == 'trial' || s == 'active') {
      return row([
        if (s == 'accepted' && unpaid)
          DjButton(
            'Call it off',
            variant: BtnVariant.secondary,
            onPressed: _busy ? null : _cancel,
          )
        else
          DjButton(
            'End hire',
            variant: BtnVariant.secondary,
            onPressed: _busy ? null : _end,
          ),
        DjButton(
          unpaid
              ? (h['trial_day'] == true ? 'Pay trial day' : 'Pay to start')
              : 'Pay ahead',
          icon: Symbols.payments_rounded,
          loading: _busy,
          onPressed: _pay,
        ),
      ]);
    }
    if (s == 'ended' && h['rating'] == null && h['worker'] != null)
      return DjButton(
        'Rate ${'${(h['worker'] as Json)['name']}'.split(' ').first}',
        icon: Symbols.star_rounded,
        onPressed: _review,
      );
    return DjButton(
      'Back',
      variant: BtnVariant.ghost,
      onPressed: () => Navigator.pop(context),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.h, required this.worker});
  final Json h;
  final bool worker;

  @override
  Widget build(BuildContext context) {
    final w = h['worker'] as Json?;
    final name = worker
        ? '${h['customer'] ?? 'Your customer'}'
        : '${w?['name'] ?? 'Waiting for a worker'}';
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((s) => s.isEmpty ? '' : s[0].toUpperCase())
        .join();
    final status = '${h['status']}';
    final funded = DateTime.tryParse('${h['funded_until']}');
    final due = DateTime.tryParse('${h['next_payment_due']}');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: DJ.heroGradient,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(
                id: '${worker ? h['customer_id'] ?? 'customer' : w?['id'] ?? 'x'}',
                initials: initials.isEmpty ? '?' : initials,
                size: 52,
                tone: DJ.brandTeal,
                photoUrl: worker
                    ? h['customer_photo_url'] as String?
                    : w?['photo_url'] as String?,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: dj(18, weight: 800, color: DJ.cream),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (!worker && w?['rating'] != null) ...[
                          Icon(
                            Symbols.star_rounded,
                            size: 15,
                            fill: 1,
                            color: DJ.gold,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${(w!['rating'] as num).toStringAsFixed(1)} · ',
                            style: dj(
                              13,
                              color: DJ.cream.withValues(alpha: .85),
                            ),
                          ),
                        ],
                        Flexible(
                          child: Text(
                            '${h['label']} · ${h['area']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: dj(
                              13,
                              color: DJ.cream.withValues(alpha: .75),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Container(
                  key: ValueKey(status),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: DJ.gold,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _label(status),
                    style: dj(12, weight: 800, color: DJ.ink),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat(
                funded == null
                    ? 'Not paid yet'
                    : 'Paid to ${_date.format(funded)}',
                'Covered',
              ),
              _Stat(due == null ? '—' : _date.format(due), 'Next payment by'),
              _Stat(
                _money(worker ? h['daily_net'] : h['daily_rate']),
                worker ? 'You get a day' : 'A day',
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _label(String s) => switch (s) {
    'offered' => 'Offer sent',
    'accepted' => 'Accepted',
    'trial' => 'Trial',
    'active' => 'Active',
    'ended' => 'Ended',
    'declined' => 'Declined',
    'cancelled' => 'Called off',
    _ => s,
  };
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: dj(14.5, weight: 800, color: DJ.cream),
        ),
        Text(label, style: dj(11.5, color: DJ.cream.withValues(alpha: .6))),
      ],
    ),
  );
}

/// offered → accepted → trial → active → ended, with the line filling as it moves.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    if (status == 'declined' || status == 'cancelled') {
      return DjCard(
        color: DJ.redSoft,
        child: Text(
          status == 'declined'
              ? 'The worker declined this offer.'
              : 'This hire was called off before it started.',
          style: dj(14, color: DJ.red),
        ),
      );
    }
    final at = _steps.indexOf(status).clamp(0, _steps.length - 1);
    return Row(
      children: [
        for (var i = 0; i < _steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: i <= at ? 1 : 0),
                duration: Duration(milliseconds: 400 + 120 * i),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Container(
                  height: 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(
                      colors: [DJ.teal, DJ.teal, DJ.line, DJ.line],
                      stops: [0, v, v, 1],
                    ),
                  ),
                ),
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= at ? DJ.teal : DJ.white,
                  border: Border.all(
                    color: i <= at ? DJ.teal : DJ.line,
                    width: 2,
                  ),
                ),
                child: i < at
                    ? Icon(Symbols.check_rounded, size: 14, color: DJ.paper)
                    : (i == at
                          ? Center(child: PulseDot(color: DJ.paper, size: 6))
                          : null),
              ),
              const SizedBox(height: 4),
              Text(
                _steps[i][0].toUpperCase() + _steps[i].substring(1),
                style: dj(
                  10.5,
                  weight: i == at ? 800 : 600,
                  color: i <= at ? DJ.navy : DJ.mute,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule({required this.h, required this.worker});
  final Json h;
  final bool worker;
  @override
  Widget build(BuildContext context) {
    final days = {
      for (final d in (h['weekdays'] as List? ?? const [])) (d as num).toInt(),
    };
    final loc = h['location'] as Json?;
    final ends = DateTime.tryParse('${h['ends_on']}');
    return DjCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var d = 1; d <= 7; d++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: days.contains(d) ? DJ.teal : DJ.sand,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _wd(d).substring(0, 2),
                    style: dj(
                      12.5,
                      weight: 800,
                      color: days.contains(d) ? DJ.paper : DJ.mute,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          MoneyRow(
            'Hours',
            '${h['start_time']} – ${h['end_time']}${h['live_in'] == true ? ' · lives in' : ''}',
          ),
          MoneyRow('Starts', _date.format(DateTime.parse('${h['starts_on']}'))),
          MoneyRow(
            'Ends',
            ends == null ? 'Until either gives notice' : _date.format(ends),
          ),
          MoneyRow(
            'Paid',
            h['pay_every'] == 'month' ? 'Monthly, ahead' : 'Weekly, ahead',
          ),
          if (h['trial_day'] == true)
            MoneyRow('Trial', 'One paid trial day first'),
          if ('${h['duties'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Duties', style: dj(12.5, weight: 700, color: DJ.mute)),
            const SizedBox(height: 3),
            Text('${h['duties']}', style: dj(14, height: 1.45)),
          ],
          if (h['address'] != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Symbols.location_on_rounded,
                  size: 18,
                  fill: 1,
                  color: DJ.teal,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${h['address']}', style: dj(14, weight: 650)),
                ),
                if (worker && loc != null)
                  Tap(
                    onTap: () => showDirections(
                      context,
                      LatLng(
                        (loc['lat'] as num).toDouble(),
                        (loc['lng'] as num).toDouble(),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        'Directions',
                        style: dj(13, weight: 750, color: DJ.teal),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A strip of day tiles: green worked, red not, blue leave, gold paid notice.
class _Days extends StatelessWidget {
  const _Days({required this.days, this.onTap});
  final List<Json> days;
  final ValueChanged<Json>? onTap;
  @override
  Widget build(BuildContext context) {
    (Color, Color, IconData?) tone(String s) => switch (s) {
      'present' => (DJ.greenSoft, DJ.green, Symbols.check_rounded),
      'absent' => (DJ.redSoft, DJ.red, Symbols.close_rounded),
      'leave' => (
        const Color(0xFFE6F0FF),
        const Color(0xFF2F6FDE),
        Symbols.beach_access_rounded,
      ),
      'notice' => (DJ.goldSoft, DJ.goldDeep, Symbols.event_busy_rounded),
      _ => (DJ.sand, DJ.mute, null),
    };
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final d = days[i];
          final date = DateTime.parse('${d['date']}');
          final t = tone('${d['status']}');
          final settled = d['settled'] == true;
          final future = date.isAfter(DateTime.now());
          return Reveal(
            index: i,
            from: const Offset(16, 0),
            child: Tap(
              onTap: onTap == null || settled || future
                  ? null
                  : () => onTap!(d),
              child: Container(
                width: 66,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: t.$1,
                  borderRadius: BorderRadius.circular(16),
                  border: d['correction'] != null
                      ? Border.all(color: t.$2, width: 1.5)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _day.format(date).split(' ').first,
                      style: dj(11.5, weight: 700, color: t.$2),
                    ),
                    Text(
                      '${date.day}',
                      style: dj(20, weight: 850, color: t.$2),
                    ),
                    if (t.$3 != null)
                      Icon(t.$3, size: 15, color: t.$2)
                    else
                      Text(
                        future ? 'planned' : '—',
                        style: dj(10, color: t.$2),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({required this.h, required this.worker});
  final Json h;
  final bool worker;
  @override
  Widget build(BuildContext context) {
    final periods = (h['periods'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    return DjCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (worker) ...[
            MoneyRow('Day rate', _money(h['daily_rate'])),
            MoneyRow('D-JOBS commission', '− ${_money(h['daily_commission'])}'),
            DashedDivider(),
            MoneyRow('You receive a day', _money(h['daily_net']), strong: true),
            const SizedBox(height: 6),
            Text(
              'Paid every Saturday for the days you worked.',
              style: dj(12.5, color: DJ.mute),
            ),
          ] else ...[
            MoneyRow('Monthly rate', _money(h['monthly_rate'])),
            MoneyRow('Day rate', _money(h['daily_rate'])),
            MoneyRow('Service & protection a day', _money(h['daily_fee'])),
            if (((h['credit'] as num?) ?? 0) > 0)
              MoneyRow('Credit for days not worked', _money(h['credit'])),
            if (periods.isNotEmpty) ...[
              const SizedBox(height: 8),
              DashedDivider(),
              const SizedBox(height: 6),
              for (final p in periods)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          p['trial'] == true
                              ? 'Trial day'
                              : '${_date.format(DateTime.parse('${p['from']}'))} – ${_date.format(DateTime.parse('${p['to']}'))} · ${p['days']} days',
                          style: dj(13.5),
                        ),
                      ),
                      Text(_money(p['charge']), style: dj(13.5, weight: 750)),
                      const SizedBox(width: 8),
                      Pill(
                        '${p['status']}',
                        tone: p['status'] == 'paid'
                            ? PillTone.teal
                            : p['status'] == 'failed'
                            ? PillTone.red
                            : PillTone.gold,
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Requests extends StatelessWidget {
  const _Requests({
    required this.requests,
    required this.me,
    required this.busy,
    required this.onAnswer,
    this.onAsk,
  });
  final List<Json> requests;
  final String me;
  final bool busy;
  final void Function(String id, bool approve) onAnswer;
  final VoidCallback? onAsk;

  static String _say(Json r) {
    final d = (r['details'] as Json?) ?? {};
    return switch (r['kind']) {
      'leave' => 'Days off ${d['from'] ?? ''} – ${d['to'] ?? ''}',
      'hours' =>
        'New schedule: ${(d['weekdays'] as List? ?? const []).map((x) => _wd((x as num).toInt())).join(', ')} ${d['start_time'] ?? ''}–${d['end_time'] ?? ''}',
      'extend' => 'Extend by ${d['months'] ?? '?'} month(s)',
      _ => '${r['kind']}',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty && onAsk == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          'Requests',
          trailing: onAsk == null
              ? null
              : Tap(
                  onTap: onAsk,
                  child: Text(
                    '+ Ask',
                    style: dj(13.5, weight: 800, color: DJ.teal),
                  ),
                ),
        ),
        if (requests.isEmpty)
          Text(
            me == 'worker'
                ? 'Need days off or different hours? Ask here.'
                : 'Want different days or hours, or a longer hire? Ask here.',
            style: dj(13.5, color: DJ.mute),
          )
        else
          for (final r in requests)
            DjCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(_say(r), style: dj(14, weight: 700)),
                      ),
                      Pill(
                        '${r['status']}',
                        tone: r['status'] == 'approved'
                            ? PillTone.teal
                            : r['status'] == 'declined'
                            ? PillTone.red
                            : PillTone.gold,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${r['asked_by'] == me ? 'You asked' : 'They asked'}${r['reason'] != null ? ' · ${r['reason']}' : ''}',
                    style: dj(12.5, color: DJ.mute),
                  ),
                  if (r['status'] == 'pending' && r['asked_by'] != me) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DjButton(
                            'Decline',
                            height: 40,
                            variant: BtnVariant.secondary,
                            onPressed: busy
                                ? null
                                : () => onAnswer('${r['id']}', false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DjButton(
                            'Approve',
                            height: 40,
                            onPressed: busy
                                ? null
                                : () => onAnswer('${r['id']}', true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
      ],
    );
  }
}

class _TextAsk extends StatefulWidget {
  const _TextAsk({
    required this.title,
    required this.hint,
    this.optional = false,
  });
  final String title, hint;
  final bool optional;
  @override
  State<_TextAsk> createState() => _TextAskState();
}

class _TextAskState extends State<_TextAsk> {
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
      DjInput(
        controller: _t,
        hint: widget.hint,
        maxLines: 3,
        minLines: 2,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      DjButton(
        'Send',
        onPressed: widget.optional || _t.text.trim().length > 2
            ? () => Navigator.pop(context, _t.text.trim())
            : null,
      ),
    ],
  );
}

class _EndForm extends StatefulWidget {
  const _EndForm({required this.worker, required this.canReplace});
  final bool worker, canReplace;
  @override
  State<_EndForm> createState() => _EndFormState();
}

class _EndFormState extends State<_EndForm> {
  final _t = TextEditingController();
  bool _work = true, _replace = false;
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        widget.worker ? 'Give notice' : 'End this hire',
        style: djDisplay(24),
      ),
      const SizedBox(height: 6),
      Text(
        'A trial ends today. Otherwise there is a week’s notice, so nobody is left stranded.',
        style: dj(13.5, color: DJ.mute, height: 1.45),
      ),
      const SizedBox(height: 14),
      DjInput(
        controller: _t,
        hint: 'Reason',
        maxLines: 3,
        minLines: 2,
        onChanged: (_) => setState(() {}),
      ),
      if (!widget.worker) ...[
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _work,
          activeThumbColor: DJ.teal,
          title: Text(
            'They work the notice week',
            style: dj(14.5, weight: 650),
          ),
          subtitle: Text(
            _work
                ? 'Normal last week'
                : 'You pay the week without needing it worked',
            style: dj(12.5, color: DJ.mute),
          ),
          onChanged: (v) => setState(() => _work = v),
        ),
        if (widget.canReplace)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _replace,
            activeThumbColor: DJ.teal,
            title: Text('Find me someone else', style: dj(14.5, weight: 650)),
            subtitle: Text(
              'Free replacement in the first 30 days',
              style: dj(12.5, color: DJ.mute),
            ),
            onChanged: (v) => setState(() => _replace = v),
          ),
      ],
      const SizedBox(height: 12),
      DjButton(
        widget.worker ? 'Give notice' : 'End hire',
        variant: BtnVariant.danger,
        onPressed: _t.text.trim().length > 2
            ? () => Navigator.pop(context, (_t.text.trim(), _work, _replace))
            : null,
      ),
    ],
  );
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm();
  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  int _r = 0;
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
      Text('How was it?', style: djDisplay(24)),
      const SizedBox(height: 16),
      Center(
        child: Stars(
          value: _r,
          size: 40,
          onChanged: (v) => setState(() => _r = v),
        ),
      ),
      const SizedBox(height: 16),
      DjInput(
        controller: _t,
        hint: 'A few words for other families (optional)',
        maxLines: 3,
        minLines: 2,
      ),
      const SizedBox(height: 14),
      DjButton(
        'Send review',
        onPressed: _r == 0
            ? null
            : () => Navigator.pop(context, (_r, _t.text.trim())),
      ),
    ],
  );
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.worker});
  final bool worker;
  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  late String _kind = widget.worker ? 'leave' : 'hours';
  DateTimeRange? _range;
  final _days = <int>{1, 2, 3, 4, 5};
  TimeOfDay _start = const TimeOfDay(hour: 7, minute: 0),
      _end = const TimeOfDay(hour: 17, minute: 0);
  int _months = 1;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String _hm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  final _iso = DateFormat('yyyy-MM-dd');

  bool get _ok => switch (_kind) {
    'leave' => _range != null,
    'hours' => _days.isNotEmpty && _days.length <= 6,
    _ => _months > 0,
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Ask for a change', style: djDisplay(24)),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        children: [
          for (final k in [if (widget.worker) 'leave', 'hours', 'extend'])
            DjChip(
              switch (k) {
                'leave' => 'Days off',
                'hours' => 'Days & hours',
                _ => 'Longer hire',
              },
              active: _kind == k,
              onTap: () => setState(() => _kind = k),
            ),
        ],
      ),
      const SizedBox(height: 14),
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: switch (_kind) {
          'leave' => DjButton(
            _range == null
                ? 'Choose the dates'
                : '${_date.format(_range!.start)} – ${_date.format(_range!.end)}',
            variant: BtnVariant.secondary,
            icon: Symbols.date_range_rounded,
            onPressed: () async {
              final r = await showDateRangePicker(
                context: context,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 180)),
              );
              if (r != null) setState(() => _range = r);
            },
          ),
          'hours' => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var d = 1; d <= 7; d++)
                    Tap(
                      onTap: () => setState(
                        () =>
                            _days.contains(d) ? _days.remove(d) : _days.add(d),
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _days.contains(d) ? DJ.teal : DJ.sand,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _wd(d).substring(0, 2),
                          style: dj(
                            12.5,
                            weight: 800,
                            color: _days.contains(d) ? DJ.paper : DJ.mute,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DjButton(
                      'From ${_hm(_start)}',
                      variant: BtnVariant.secondary,
                      height: 44,
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: _start,
                        );
                        if (t != null) setState(() => _start = t);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DjButton(
                      'To ${_hm(_end)}',
                      variant: BtnVariant.secondary,
                      height: 44,
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: _end,
                        );
                        if (t != null) setState(() => _end = t);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          _ => Row(
            children: [
              Text('Extend by', style: dj(15, weight: 650)),
              const Spacer(),
              IconBtn(
                Symbols.remove_rounded,
                onTap: _months > 1 ? () => setState(() => _months--) : null,
              ),
              SizedBox(
                width: 44,
                child: Center(
                  child: Roll(
                    child: Text(
                      '$_months',
                      key: ValueKey(_months),
                      style: djDisplay(24),
                    ),
                  ),
                ),
              ),
              IconBtn(
                Symbols.add_rounded,
                onTap: _months < 12 ? () => setState(() => _months++) : null,
              ),
              Text(
                ' month${_months == 1 ? '' : 's'}',
                style: dj(15, weight: 650),
              ),
            ],
          ),
        },
      ),
      const SizedBox(height: 12),
      DjInput(
        controller: _reason,
        hint: 'Reason (optional)',
        maxLines: 2,
        minLines: 1,
      ),
      const SizedBox(height: 14),
      DjButton(
        'Send request',
        onPressed: !_ok
            ? null
            : () => Navigator.pop(context, (
                _kind,
                <String, Object?>{
                  if (_kind == 'leave') ...{
                    'from': _iso.format(_range!.start),
                    'to': _iso.format(_range!.end),
                  },
                  if (_kind == 'hours') ...{
                    'weekdays': (_days.toList()..sort()),
                    'start_time': _hm(_start),
                    'end_time': _hm(_end),
                  },
                  if (_kind == 'extend') 'months': _months,
                  if (_reason.text.trim().isNotEmpty)
                    'reason': _reason.text.trim(),
                },
              )),
      ),
    ],
  );
}
