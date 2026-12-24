import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/core/payments/payment_history.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/artisan/screens/earnings/withdraw_sheet.dart';

double _cedis(Object? pesewas) => ((pesewas as num?) ?? 0) / 100;

String _when(Object? at) {
  final t = DateTime.tryParse('$at')?.toLocal();
  return t == null ? '' : DateFormat('d MMM, HH:mm').format(t);
}

/// The artisan's real wallet: GET /artisan/earnings (balance, this week, money in, the last
/// ten payouts), GET /artisan/payout-account and the tax building up (GET /artisan/tax).
/// The artisan withdraws their wallet themselves (POST /artisan/withdrawals); each payment unlocks 24 h after it is earned.
class RealEarningsScreen extends StatefulWidget {
  const RealEarningsScreen({super.key});
  @override
  State<RealEarningsScreen> createState() => _RealEarningsScreenState();
}

class _RealEarningsScreenState extends State<RealEarningsScreen> {
  Json? _earnings, _account, _tax;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<DjobsApi>();
    try {
      final r = await Future.wait([
        api.artisanEarnings(),
        api.getPayoutAccount().then<Json?>((v) => v, onError: (Object _) => null),
        api.artisanTax(year: DateTime.now().year).then<Json?>((v) => v, onError: (Object _) => null),
      ]);
      if (!mounted) return;
      setState(() {
        final e = r[0]!;
        _earnings = (e['data'] as Json?) ?? e;
        _account = (r[1]?['data'] as Json?) ?? r[1];
        _tax = (r[2]?['data'] as Json?) ?? r[2];
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.status == 403 ? 'Your wallet opens once D-JOBS has verified you.' : e.message;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final e = _earnings;
    // Newer servers send "wallet"; production may not yet: then there's no Withdraw button.
    final w = e?['wallet'] as Json?;
    final canWithdraw = w != null && ((w['withdrawable'] as num?) ?? 0) > 0 && w['on_hold'] != true;
    final entries = (e?['entries'] as List? ?? const []).whereType<Json>().toList();
    final payouts = (e?['payouts'] as List? ?? const []).whereType<Json>().toList();
    final q = _tax?['this_quarter'] as Json?;
    final taxNow = _cedis(q?['mts']) + _cedis(q?['permit']);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: RefreshIndicator(
        color: DJ.teal,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(20, top + 16, 20, 24),
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [DJ.heroA, DJ.heroB]),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Earnings', style: dj(17, weight: 750, color: DJ.cream)),
                  const SizedBox(height: 18),
                  Text('WALLET BALANCE', style: dj(11.5, weight: 800, color: DJ.gold, spacing: .1)),
                  const SizedBox(height: 4),
                  if (_loading && e == null)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: DJ.cream)))
                  else
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: _cedis(w?['balance'] ?? e?['balance'])),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Text(ghs(v), style: djDisplay(40, color: DJ.cream, weight: 870)),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    e == null ? ' ' : '${ghs(_cedis(e['this_week']))} earned this week · ${e['jobs_done'] ?? 0} job${e['jobs_done'] == 1 ? '' : 's'} done',
                    style: dj(13.5, color: DJ.cream.withValues(alpha: .7)),
                  ),
                  if (w != null) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _Bit('Withdraw now', ghs(_cedis(w['withdrawable'])), DJ.gold),
                        const SizedBox(width: 8),
                        _Bit(
                          'Available later',
                          ghs(_cedis(w['locked'])),
                          DJ.cream,
                          sub: w['next_unlock_at'] == null ? null : 'from ${_when(w['next_unlock_at'])}',
                        ),
                        if (((w['on_the_way'] as num?) ?? 0) > 0) ...[
                          const SizedBox(width: 8),
                          _Bit('On its way', ghs(_cedis(w['on_the_way'])), DJ.cream),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (w['on_hold'] == true)
                      _Note(Symbols.pause_circle_rounded, 'Your wallet is on hold while D-JOBS looks into a problem. You can withdraw once it is settled.')
                    else
                      DjButton(
                        canWithdraw ? 'Withdraw' : 'Nothing to withdraw yet',
                        variant: BtnVariant.gold,
                        icon: Symbols.arrow_outward_rounded,
                        onPressed: canWithdraw
                            ? () async {
                                HapticFeedback.selectionClick();
                                final nw = await showWithdrawSheet(context, wallet: w, account: _account);
                                if (!mounted) return;
                                if (nw != null && nw.isNotEmpty) setState(() => _earnings = {...?_earnings, 'wallet': nw});
                                _load(); // tax may have been taken, and a new payout listed
                              }
                            : null,
                      ),
                    if (!canWithdraw && w['on_hold'] != true && ((w['locked'] as num?) ?? 0) > 0) ...[
                      const SizedBox(height: 8),
                      Text('New earnings can be withdrawn 24 hours after they arrive.', textAlign: TextAlign.center, style: dj(12, color: DJ.cream.withValues(alpha: .7))),
                    ],
                  ] else ...[
                    const SizedBox(height: 16),
                    _Note(Symbols.schedule_send_rounded, 'Your earnings are sent to ${_account?['label'] ?? 'your payout account'}.'),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    ErrorBanner(_error!),
                    const SizedBox(height: 10),
                  ],
                  DjCard(
                    onTap: () async {
                      await djPush(context, const PaymentSettingsScreen(artisan: true));
                      if (mounted) _load();
                    },
                    child: Row(
                      children: [
                        IconTile(Symbols.account_balance_wallet_rounded, size: 44, bg: DJ.tealSoft, fg: DJ.teal),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Payout account', style: dj(15, weight: 750)),
                              Text(
                                [if (_account?['label'] != null) '${_account!['label']}', if ((_account?['wallet'] ?? '') != '') '${_account!['wallet']}'].join(' · ').ifEmpty('Choose where your earnings are sent'),
                                style: dj(12.5, color: DJ.mute),
                              ),
                            ],
                          ),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                      ],
                    ),
                  ),
                  DjCard(
                    margin: const EdgeInsets.only(top: 10),
                    onTap: () => djPush(context, const RealTaxScreen()),
                    child: Row(
                      children: [
                        IconTile(Symbols.account_balance_rounded, size: 44, bg: DJ.goldSoft, fg: DJ.goldDeep),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Tax ${q?['quarter'] ?? 'this quarter'}', style: dj(15, weight: 750)),
                              Text('Taken once, at quarter end', style: dj(12.5, color: DJ.mute)),
                            ],
                          ),
                        ),
                        Text(_tax == null ? '—' : ghs(taxNow), style: dj(15.5, weight: 800, tabular: true)),
                        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                      ],
                    ),
                  ),
                    DjCard(
                    margin: const EdgeInsets.only(top: 10),
                    onTap: () => djPush(context, const PaymentHistoryScreen(artisan: true)),
                    child: Row(
                      children: [
                        IconTile(Symbols.history_rounded, size: 42, bg: DJ.goldSoft, fg: DJ.goldDeep),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Payment history', style: dj(15, weight: 750)),
                              Text('What you paid: rides, plans and more', style: dj(12.5, color: DJ.mute)),
                            ],
                          ),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                      ],
                    ),
                  ),
                  SectionLabel('Money in'),
                  if (entries.isEmpty)
                    _Empty(_loading ? 'Loading…' : 'No money in yet. When a customer confirms a job, your pay lands here.')
                  else
                    for (final (i, m) in entries.take(20).indexed) Rise(index: i, child: _EntryTile(m: m)),
                  SectionLabel('Withdrawals'),
                  if (payouts.isEmpty)
                    _Empty(_loading ? 'Loading…' : 'No withdrawals yet. Tap Withdraw when money is ready.')
                  else
                    for (final (i, p) in payouts.indexed) Rise(index: i, child: _PayoutTile(p: p)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// A small figure in the wallet card: label over amount.
class _Bit extends StatelessWidget {
  const _Bit(this.label, this.value, this.color, {this.sub});
  final String label, value;
  final Color color;
  final String? sub;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(11.5, color: DJ.cream.withValues(alpha: .7))),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: dj(16, weight: 850, color: color, tabular: true))),
          if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(10.5, color: DJ.cream.withValues(alpha: .6))),
        ],
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: DJ.cream.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Icon(icon, color: DJ.gold, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: dj(12.5, color: DJ.cream.withValues(alpha: .85), height: 1.4))),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => DjCard(child: Text(text, style: dj(13.5, color: DJ.mute, height: 1.45)));
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.m});
  final Json m;
  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (m['kind']) {
      'job_settlement' => ('Job paid', Symbols.task_alt_rounded),
      'job_cancellation' => ('Call-out fee', Symbols.local_shipping_rounded),
      'tip' => ('Tip', Symbols.volunteer_activism_rounded),
      'materials_settlement' => ('Materials recovered', Symbols.inventory_2_rounded),
      'shift_settlement' => ('Shift paid', Symbols.badge_rounded),
      'hire_week' => ('Hire week paid', Symbols.event_available_rounded),
      _ => ('${m['kind'] ?? 'Money in'}'.replaceAll('_', ' '), Symbols.payments_rounded),
    };
    final amount = _cedis(m['amount']);
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          IconTile(icon, size: 40, bg: DJ.tealSoft, fg: DJ.teal),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: dj(14.5, weight: 750)),
                Text([if (m['ref'] != null) '${m['ref']}', _when(m['at'])].where((s) => s.isNotEmpty).join(' · '), style: dj(12, color: DJ.mute)),
              ],
            ),
          ),
          Text('${amount >= 0 ? '+' : '–'}${cedi(amount.abs())}', style: dj(15.5, weight: 850, color: amount >= 0 ? DJ.teal : DJ.red, tabular: true)),
        ],
      ),
    );
  }
}

class _PayoutTile extends StatelessWidget {
  const _PayoutTile({required this.p});
  final Json p;
  @override
  Widget build(BuildContext context) {
    final status = '${p['status']}';
    final (label, tone) = switch (status) {
      'paid' => ('Paid', PillTone.teal),
      'processing' => ('On its way', PillTone.gold),
      'ready' => ('Next batch', PillTone.neutral),
      'review' => ('Being checked', PillTone.gold),
      'held' => ('On hold', PillTone.red),
      'failed' => ('Not completed', PillTone.red),
      _ => (status, PillTone.neutral),
    };
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          IconTile(Symbols.arrow_outward_rounded, size: 40, bg: DJ.goldSoft, fg: DJ.goldDeep),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('To ${p['bank'] ?? p['wallet'] ?? 'your account'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14.5, weight: 750)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Pill(label, tone: tone),
                    const SizedBox(width: 8),
                    Flexible(child: Text(_when(p['at']), style: dj(12, color: DJ.mute))),
                  ],
                ),
              ],
            ),
          ),
          Text(cedi(_cedis(p['amount'])), style: dj(15.5, weight: 850, tabular: true)),
        ],
      ),
    );
  }
}

/// The artisan's real tax screen (GET /artisan/tax): this quarter building up, TIN,
/// anything still owed, and statements by quarter.
class RealTaxScreen extends StatefulWidget {
  const RealTaxScreen({super.key});
  @override
  State<RealTaxScreen> createState() => _RealTaxScreenState();
}

class _RealTaxScreenState extends State<RealTaxScreen> {
  late Future<Json> _f = _load();

  Future<Json> _load() async {
    final r = await context.read<DjobsApi>().artisanTax(year: DateTime.now().year);
    return (r['data'] as Json?) ?? r;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(title: 'Tax & levies', onBack: () => Navigator.pop(context)),
          Expanded(
            child: FutureBuilder<Json>(
              future: _f,
              builder: (context, snap) {
                if (snap.hasError) {
                  final m = snap.error is ApiException ? (snap.error as ApiException).message : 'Couldn’t load your tax.';
                  return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(m, textAlign: TextAlign.center, style: dj(14, color: DJ.mute))));
                }
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final t = snap.data!;
                final q = (t['this_quarter'] as Json?) ?? const {};
                final tin = (t['tin'] as Json?) ?? const {};
                final quarters = (t['quarters'] as List? ?? const []).whereType<Json>().toList();
                return RefreshIndicator(
                  color: DJ.teal,
                  onRefresh: () async {
                    final f = _load();
                    setState(() => _f = f);
                    await f;
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
                    children: [
                      DjCard(
                        color: DJ.brandNavy,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${q['quarter'] ?? 'This quarter'} · so far', style: dj(13, weight: 700, color: DJ.gold)),
                            const SizedBox(height: 6),
                            Text(ghs(_cedis(q['mts']) + _cedis(q['permit'])), style: djDisplay(34, color: DJ.cream)),
                            const SizedBox(height: 4),
                            Text('On ${ghs(_cedis(q['turnover']))} earned. Taken once when the quarter ends${q['ends'] != null ? ' (${q['ends']})' : ''}, never per job.', style: dj(12.5, color: DJ.cream.withValues(alpha: .8), height: 1.4)),
                          ],
                        ),
                      ),
                      SectionLabel('Breakdown'),
                      DjCard(
                        child: Column(
                          children: [
                            MoneyRow('Turnover', ghs(_cedis(q['turnover']))),
                            MoneyRow('Tax (MTS)', ghs(_cedis(q['mts']))),
                            MoneyRow('Assembly permit', ghs(_cedis(q['permit']))),
                            if (_cedis(t['outstanding']) > 0) MoneyRow('Still owed from before', ghs(_cedis(t['outstanding']))),
                          ],
                        ),
                      ),
                      SectionLabel('Your details'),
                      DjCard(
                        child: Column(
                          children: [
                            MoneyRow('TIN (Ghana Card)', '${tin['label'] ?? tin['status'] ?? '—'}'),
                            MoneyRow('Trade class', '${(t['trade_class'] as Json?)?['label'] ?? '—'}'),
                            MoneyRow('District', '${t['district'] ?? '—'}'),
                            MoneyRow('Tax clearance', t['clearance_eligible'] == true ? 'Eligible' : 'Not yet'),
                          ],
                        ),
                      ),
                      SectionLabel('Quarters ${t['year'] ?? ''}'),
                      if (quarters.isEmpty)
                        DjCard(child: Text('No quarter settled yet this year.', style: dj(13.5, color: DJ.mute)))
                      else
                        for (final r in quarters)
                          DjCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('${r['quarter']}', style: dj(15, weight: 750)),
                                const SizedBox(height: 6),
                                MoneyRow('Turnover', ghs(_cedis(r['turnover']))),
                                MoneyRow('MTS paid / due', '${ghs(_cedis(r['mts_paid']))} / ${ghs(_cedis(r['mts_due']))}'),
                                MoneyRow('Permit paid / due', '${ghs(_cedis(r['permit_paid']))} / ${ghs(_cedis(r['permit_due']))}'),
                                if (r['gra_reference'] != null) MoneyRow('GRA reference', '${r['gra_reference']}'),
                              ],
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
