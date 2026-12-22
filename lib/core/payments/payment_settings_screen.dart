import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class PaymentSettingsScreen extends StatefulWidget {
  const PaymentSettingsScreen({super.key, required this.artisan});
  final bool artisan;

  @override
  State<PaymentSettingsScreen> createState() => _PaymentSettingsScreenState();
}

class _PaymentSettingsScreenState extends State<PaymentSettingsScreen> {
  late Future<List<Json>> _data;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<List<Json>> _load() async {
    final api = context.read<DjobsApi>();
    final calls = <Future<Json>>[api.getPaymentOptions()];
    if (widget.artisan) {
      calls.add(api.getPayoutAccount());
    } else {
      calls.add(api.listMyRefunds());
    }
    return Future.wait(calls);
  }

  Future<void> _refresh() async {
    setState(() {
      _error = null;
      _data = _load();
    });
    await _data;
  }

  Future<void> _savePayout(String method) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().setPayoutAccount({'method': method});
      await _refresh();
    } on ApiException catch (e) {
      if (mounted) {
        if (await handleFaceCheckError(context, e)) {
          await _savePayout(method);
          return;
        }
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(
            title: widget.artisan ? 'Payout account' : 'Payment methods',
            onBack: () => Navigator.pop(context),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final message = snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load payment settings.';
                  return _ErrorPanel(message: message, onRetry: _refresh);
                }
                if (!snapshot.hasData) return Center(child: Spinner());
                final options = _payload(snapshot.data![0]);
                final secondary = _payload(snapshot.data![1]);
                final networks = (options['networks'] as List? ?? const [])
                    .whereType<String>()
                    .toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
                  children: [
                    Reveal(
                      child: DjCard(
                        color: DJ.brandNavy,
                        child: Row(
                          children: [
                            Icon(
                              Symbols.account_balance_wallet_rounded,
                              color: DJ.gold,
                              size: 30,
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.artisan
                                        ? 'Your earnings, your choice'
                                        : 'Secure payments',
                                    style: dj(17, weight: 800, color: DJ.cream),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.artisan
                                        ? 'Choose where D-JOBS sends your payouts.'
                                        : 'Payment prompts go to your selected mobile money wallet.',
                                    style: dj(
                                      13,
                                      color: DJ.cream.withValues(alpha: .78),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.artisan) ...[
                      SectionLabel('Payout destination'),
                      DjCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${secondary['label'] ?? 'Mobile money'}',
                              style: dj(16, weight: 750),
                            ),
                            if ('${secondary['wallet'] ?? ''}'.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  '${secondary['wallet']}',
                                  style: djMono(13, color: DJ.mute),
                                ),
                              ),
                            const SizedBox(height: 14),
                            _MethodChoice(
                              title: 'Mobile money',
                              subtitle: 'Paid to your registered wallet',
                              active: secondary['method'] != 'bank',
                              onTap: _saving ? null : () => _savePayout('momo'),
                            ),
                            const SizedBox(height: 8),
                            _MethodChoice(
                              title: 'Bank account',
                              subtitle: options['bank_payouts'] == true
                                  ? 'Transfer to an account in your name'
                                  : 'Not available yet',
                              active: secondary['method'] == 'bank',
                              enabled: options['bank_payouts'] == true,
                              onTap: _saving || options['bank_payouts'] != true
                                  ? null
                                  : () => _savePayout('bank'),
                            ),
                            if (_saving)
                              const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: LinearProgressIndicator(minHeight: 3),
                              ),
                          ],
                        ),
                      ),
                    ] else ...[
                      SectionLabel('Ways to pay'),
                      DjCard(
                        child: Column(
                          children: [
                            for (final (i, network) in networks.indexed) ...[
                              if (i > 0) Divider(color: DJ.line),
                              MoneyRow(_networkName(network), 'Available'),
                            ],
                            Divider(color: DJ.line),
                            MoneyRow(
                              'Card payments',
                              options['card'] == true
                                  ? 'Available'
                                  : 'Coming soon',
                            ),
                          ],
                        ),
                      ),
                      SectionLabel('Refunds'),
                      if ((secondary['data'] as List? ?? const []).isEmpty)
                        DjCard(
                          child: Text(
                            'No refunds yet. Any refund on a booking will appear here.',
                            style: dj(14, color: DJ.mute, height: 1.45),
                          ),
                        )
                      else
                        for (final (i, refund)
                            in (secondary['data'] as List)
                                .whereType<Json>()
                                .indexed)
                          Reveal(
                            index: i,
                            child: DjCard(
                              margin: const EdgeInsets.only(bottom: 9),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          cedi(
                                            ((refund['amount'] as num?) ?? 0) /
                                                100,
                                          ),
                                          style: dj(18, weight: 800),
                                        ),
                                      ),
                                      Pill(
                                        '${refund['status'] ?? 'Pending'}',
                                        tone: refund['status'] == 'paid'
                                            ? PillTone.teal
                                            : PillTone.gold,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${refund['reason'] ?? 'Booking refund'}',
                                    style: dj(13, color: DJ.mute),
                                  ),
                                  if (refund['needs_wallet'] == true) ...[
                                    const SizedBox(height: 12),
                                    DjButton(
                                      'Add refund wallet',
                                      height: 44,
                                      variant: BtnVariant.secondary,
                                      onPressed: () => _walletSheet(refund),
                                    ),
                                  ] else if ('${refund['wallet'] ?? ''}'
                                      .isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'Refund to ${refund['wallet']}',
                                        style: dj(12.5, color: DJ.mute),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!, style: dj(13, color: DJ.red)),
                      ),
                    if (options['bank_payouts'] != true && widget.artisan)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'Bank withdrawals will appear here once supported.',
                          style: dj(13, color: DJ.mute),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _walletSheet(Json refund) async {
    final phone = TextEditingController();
    var network = 'mtn';
    var busy = false;
    String? error;
    final result = await showDjSheet<bool>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Where should we send it?', style: dj(20, weight: 800)),
            const SizedBox(height: 6),
            Text(
              'Enter the mobile money wallet for this refund.',
              style: dj(14, color: DJ.mute),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: network,
              decoration: const InputDecoration(labelText: 'Network'),
              items: const [
                DropdownMenuItem(value: 'mtn', child: Text('MTN MoMo')),
                DropdownMenuItem(value: 'telecel', child: Text('Telecel Cash')),
                DropdownMenuItem(
                  value: 'airteltigo',
                  child: Text('AirtelTigo Money'),
                ),
              ],
              onChanged: busy
                  ? null
                  : (v) => setSheetState(() => network = v ?? 'mtn'),
            ),
            const SizedBox(height: 10),
            DjInput(
              controller: phone,
              hint: '024 123 4567',
              keyboardType: TextInputType.phone,
              prefixIcon: Symbols.call_rounded,
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: dj(13, color: DJ.red)),
              ),
            const SizedBox(height: 16),
            DjButton(
              'Save wallet',
              loading: busy,
              onPressed:
                  phone.text.replaceAll(RegExp(r'\D'), '').length < 9 || busy
                  ? null
                  : () async {
                      setSheetState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await context.read<DjobsApi>().setRefundWallet(
                          '${refund['id']}',
                          network,
                          phone.text.trim(),
                        );
                        if (sheetContext.mounted)
                          Navigator.pop(sheetContext, true);
                      } on ApiException catch (e) {
                        setSheetState(() {
                          error = e.message;
                          busy = false;
                        });
                      }
                    },
            ),
          ],
        ),
      ),
    );
    phone.dispose();
    if (result == true && mounted) await _refresh();
  }

  String _networkName(String value) => switch (value) {
    'mtn' => 'MTN MoMo',
    'telecel' => 'Telecel Cash',
    'airteltigo' => 'AirtelTigo Money',
    _ => value,
  };
}

Json _payload(Json response) =>
    response['data'] is Json ? response['data'] as Json : response;

class _MethodChoice extends StatelessWidget {
  const _MethodChoice({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.enabled = true,
  });
  final String title, subtitle;
  final bool active, enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: enabled ? onTap : null,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active ? DJ.accentSoft : DJ.sand,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            active
                ? Symbols.radio_button_checked_rounded
                : Symbols.radio_button_unchecked_rounded,
            color: active ? DJ.teal : DJ.mute,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: dj(
                    14,
                    weight: 700,
                    color: enabled ? DJ.navy : DJ.mute,
                  ),
                ),
                Text(subtitle, style: dj(12, color: DJ.mute)),
              ],
            ),
          ),
          if (!enabled)
            Icon(Symbols.lock_clock_rounded, color: DJ.faint, size: 18),
        ],
      ),
    ),
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 14),
          DjButton('Try again', onPressed: onRetry),
        ],
      ),
    ),
  );
}
