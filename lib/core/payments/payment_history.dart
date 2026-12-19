import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Every mobile money payment the person made, newest first.
/// Customers: GET /payments (filtered by status on the server).
/// Artisans: GET /artisan/payments (rides, plans… filtered here).
class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key, required this.artisan});
  final bool artisan;
  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

const _filters = [(null, 'All'), ('pending', 'Waiting'), ('succeeded', 'Paid'), ('failed', 'Failed'), ('expired', 'Expired')];

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  String? _status;
  List<Json>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<DjobsApi>();
    try {
      final r = widget.artisan ? await api.listArtisanPayments() : await api.listMyPayments(status: _status);
      var rows = (r['data'] as List? ?? const []).whereType<Json>().toList();
      if (widget.artisan && _status != null) rows = rows.where((p) => p['status'] == _status).toList();
      if (mounted) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _pick(String? s) {
    if (s == _status) return;
    setState(() {
      _status = s;
      _rows = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final paid = (rows ?? const <Json>[]).where((p) => p['status'] == 'succeeded' && p['returned'] != true).fold<double>(0, (s, p) => s + ((p['amount'] as num?) ?? 0) / 100);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Payment history', onBack: () => Navigator.pop(context)),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (code, label) in _filters)
                    Padding(padding: const EdgeInsets.only(right: 8), child: DjChip(label, active: _status == code, onTap: () => _pick(code))),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: DJ.teal,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                  children: [
                    if (_error != null)
                      DjCard(child: Text(_error!, style: dj(13.5, color: DJ.red, height: 1.4)))
                    else if (rows == null)
                      const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                    else if (rows.isEmpty)
                      DjCard(
                        child: Text(
                          _status == null ? 'No payments yet.' : 'No ${_filters.firstWhere((f) => f.$1 == _status).$2.toLowerCase()} payments.',
                          style: dj(13.5, color: DJ.mute),
                        ),
                      )
                    else ...[
                      if (_status == null || _status == 'succeeded')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text('${rows.length} payment${rows.length == 1 ? '' : 's'} · ${ghs(paid)} paid', style: dj(13, weight: 650, color: DJ.mute)),
                        ),
                      for (final (i, p) in rows.indexed) Rise(index: i, child: PaymentRow(p: p)),
                    ],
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

/// One payment: what it was for, how much, how it went.
class PaymentRow extends StatelessWidget {
  const PaymentRow({super.key, required this.p});
  final Json p;

  static (String, IconData) purpose(Object? v) => switch (v) {
    'job_escrow' => ('Job payment', Symbols.lock_rounded),
    'fee_revision' || 'revision_topup' || 'fee_topup' => ('New fee top-up', Symbols.request_quote_rounded),
    'tip' => ('Tip', Symbols.volunteer_activism_rounded),
    'materials' || 'materials_payment' => ('Materials', Symbols.inventory_2_rounded),
    'ride' || 'ride_fare' => ('Ride to a job', Symbols.directions_car_rounded),
    'subscription' || 'plan' => ('Plan', Symbols.workspace_premium_rounded),
    'hire' || 'hire_period' => ('Hire', Symbols.event_available_rounded),
    _ => ('${v ?? 'Payment'}'.replaceAll('_', ' '), Symbols.payments_rounded),
  };

  @override
  Widget build(BuildContext context) {
    final (what, icon) = purpose(p['purpose']);
    final status = '${p['status']}';
    final returned = p['returned'] == true;
    final (label, tone) = switch (status) {
      'succeeded' when returned => ('Refunded', PillTone.gold),
      'succeeded' => ('Paid', PillTone.teal),
      'pending' => (p['checking'] == true ? 'Being checked' : 'Waiting', PillTone.gold),
      'failed' => ('Failed', PillTone.red),
      'expired' => ('Expired', PillTone.neutral),
      _ => (status, PillTone.neutral),
    };
    final at = DateTime.tryParse('${p['completed_at'] ?? p['created_at']}')?.toLocal();
    final network = switch (p['network']) {
      'mtn' => 'MTN MoMo',
      'telecel' => 'Telecel Cash',
      'airteltigo' => 'AirtelTigo Money',
      'card' => 'Card',
      _ => '',
    };
    final ref = p['reference'] is Map ? (p['reference'] as Map)['ref'] ?? '' : '';
    final note = status == 'failed' || status == 'expired' || returned ? (p['failure_reason'] ?? p['message']) : null;
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(icon, size: 40, bg: DJ.tealSoft, fg: DJ.teal),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(what, style: dj(14.5, weight: 750)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Pill(label, tone: tone),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            [if (network.isNotEmpty) network, if ('$ref'.isNotEmpty) '$ref', if (at != null) DateFormat('d MMM, HH:mm').format(at)].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: dj(12, color: DJ.mute),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(cedi(((p['amount'] as num?) ?? 0) / 100), style: dj(15.5, weight: 850, tabular: true, color: status == 'succeeded' && !returned ? null : DJ.mute)),
            ],
          ),
          if (note != null && '$note'.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('$note', style: dj(12.5, color: DJ.mute, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
