import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/core/payments/payment_history.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/auth/auth_widgets.dart' show ErrorBanner;

double _cedis(Object? pesewas) => ((pesewas as num?) ?? 0) / 100;

/// What the customer has paid, job by job, straight from the server. Customers have no
/// wallet: money goes into escrow per job and comes back as refunds.
/// GET /jobs for the list; GET /jobs/{job} for one job's money (fee, service fee, total,
/// held in escrow, refunds, a payment in progress).
class MyPaymentsScreen extends StatefulWidget {
  const MyPaymentsScreen({super.key});
  @override
  State<MyPaymentsScreen> createState() => _MyPaymentsScreenState();
}

class _MyPaymentsScreenState extends State<MyPaymentsScreen> {
  List<Json>? _jobs;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<DjobsApi>().listMyJobs();
      final rows = (r['data'] as List? ?? const []).whereType<Json>().toList();
      if (mounted) {
        setState(() {
          _jobs = rows;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobs = _jobs;
    // Jobs with money: anything booked (a fee was agreed). Open requests have nothing paid yet.
    final paid = (jobs ?? const <Json>[]).where((j) => j['fee'] != null || j['status'] != 'open').where((j) => !(j['status'] == 'cancelled' && j['fee'] == null)).toList();
    final total = paid.where((j) => j['status'] != 'cancelled').fold<double>(0, (s, j) => s + _cedis(j['fee']));
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'My payments', onBack: () => Navigator.pop(context)),
            Expanded(
              child: RefreshIndicator(
                color: DJ.teal,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
                  children: [
                    DjCard(
                      color: DJ.brandNavy,
                      child: Row(
                        children: [
                          Icon(Symbols.lock_rounded, color: DJ.gold, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(jobs == null ? 'Loading…' : '${ghs(total)} in labour on ${paid.length} job${paid.length == 1 ? '' : 's'}', style: dj(16.5, weight: 800, color: DJ.cream)),
                                const SizedBox(height: 4),
                                Text('You pay per job by MoMo. The money is held in escrow and only released when you confirm the work.', style: dj(12.5, color: DJ.cream.withValues(alpha: .8), height: 1.4)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    DjCard(
                      onTap: () => djPush(context, const PaymentSettingsScreen(artisan: false)),
                      child: Row(
                        children: [
                          IconTile(Symbols.currency_exchange_rounded, size: 42, bg: DJ.tealSoft, fg: DJ.teal),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Refunds & ways to pay', style: dj(15, weight: 750)),
                                Text('Every refund, and where it is sent', style: dj(12.5, color: DJ.mute)),
                              ],
                            ),
                          ),
                          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                        ],
                      ),
                    ),
                    DjCard(
                      margin: const EdgeInsets.only(top: 10),
                      onTap: () => djPush(context, const PaymentHistoryScreen(artisan: false)),
                      child: Row(
                        children: [
                          IconTile(Symbols.history_rounded, size: 42, bg: DJ.goldSoft, fg: DJ.goldDeep),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Payment history', style: dj(15, weight: 750)),
                                Text('Every MoMo payment: paid, waiting, failed', style: dj(12.5, color: DJ.mute)),
                              ],
                            ),
                          ),
                          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                        ],
                      ),
                    ),
                    if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
                    SectionLabel('By job'),
                    if (jobs == null)
                      const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                    else if (paid.isEmpty)
                      DjCard(child: Text('Nothing paid yet. When you book an artisan, the payment shows here.', style: dj(13.5, color: DJ.mute, height: 1.45)))
                    else
                      for (final (i, j) in paid.indexed) Rise(index: i, child: _JobMoneyTile(j: j)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JobMoneyTile extends StatelessWidget {
  const _JobMoneyTile({required this.j});
  final Json j;
  @override
  Widget build(BuildContext context) {
    final cat = categoryById('${j['category'] ?? 'handyman'}');
    final at = DateTime.tryParse('${j['created_at']}')?.toLocal();
    final status = '${j['status']}';
    final (label, tone) = switch (status) {
      'cancelled' => ('Cancelled', PillTone.red),
      'rated' || 'completed' => ('Done', PillTone.neutral),
      'disputed' => ('Under review', PillTone.gold),
      _ => ('In escrow', PillTone.teal),
    };
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () => showDjSheet<void>(context, scroll: true, builder: (_) => _JobMoney(id: '${j['id']}', ref: '${j['ref'] ?? ''}')),
      child: Row(
        children: [
          IconTile(cat.icon, size: 42, radius: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cat.name, style: dj(14.5, weight: 750)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Pill(label, tone: tone),
                    const SizedBox(width: 8),
                    Flexible(child: Text('${j['ref'] ?? ''}${at == null ? '' : ' · ${DateFormat('d MMM').format(at)}'}', style: djMono(11.5, color: DJ.faint))),
                  ],
                ),
              ],
            ),
          ),
          if (j['fee'] != null) Text(cedi(_cedis(j['fee'])), style: dj(15.5, weight: 800, tabular: true)),
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    );
  }
}

/// One job's money, as the server has it (CustomerJob.money, refunds, pending_payment).
class _JobMoney extends StatelessWidget {
  const _JobMoney({required this.id, required this.ref});
  final String id, ref;
  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: context.read<DjobsApi>().getJob(id),
    builder: (context, snap) {
      if (snap.hasError) return Padding(padding: const EdgeInsets.all(20), child: Text('Couldn’t load this job’s payment. Try again.', style: dj(14, color: DJ.mute)));
      if (!snap.hasData) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
      final d = (snap.data!['data'] as Json?) ?? snap.data!;
      final m = (d['money'] as Json?) ?? const {};
      final refunds = (d['refunds'] as List? ?? const []).whereType<Json>().toList();
      final pending = d['pending_payment'] as Json?;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(ref, style: djDisplay(24)),
          const SizedBox(height: 4),
          Text(categoryById('${d['category'] ?? 'handyman'}').name, style: dj(14, color: DJ.mute)),
          const SizedBox(height: 16),
          if (m['fee'] != null) MoneyRow('Artisan’s fee', ghs(_cedis(m['fee']))),
          MoneyRow('Service & protection fee', ghs(_cedis(m['service_fee'])), muted: true),
          if (m['total'] != null) ...[DashedDivider(), MoneyRow('You paid', ghs(_cedis(m['total'])), strong: true)],
          const SizedBox(height: 8),
          MoneyRow('Held in escrow now', ghs(_cedis(m['escrow_held']))),
          if (m['callout_paid'] != null) MoneyRow('Call-out paid to artisan', ghs(_cedis(m['callout_paid']))),
          if (m['refund_due'] != null) MoneyRow('Refund due to you', ghs(_cedis(m['refund_due']))),
          if (refunds.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Refunds', style: dj(15, weight: 750)),
            for (final r in refunds)
              MoneyRow(
                '${r['status'] == 'paid' ? 'Paid' : 'In progress'}${r['paid_at'] != null ? ' · ${DateFormat('d MMM').format(DateTime.parse('${r['paid_at']}').toLocal())}' : ''}',
                ghs(_cedis(r['amount'])),
              ),
          ],
          if (pending != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(12)),
              child: Text('${pending['message'] ?? 'A payment is in progress. Approve the prompt on your phone.'}', style: dj(13, color: DJ.goldInk, height: 1.4)),
            ),
          ],
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
