import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/payments/payment_settings_screen.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Withdraw from the D-JOBS wallet to the payout account (POST /artisan/withdrawals).
/// Returns the server's updated wallet when something was sent, so the screen updates at once.
Future<Json?> showWithdrawSheet(BuildContext context, {required Json wallet, Json? account}) =>
    showDjSheet<Json>(context, builder: (_) => _WithdrawSheet(wallet: wallet, account: account));

class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet({required this.wallet, this.account});
  final Json wallet;
  final Json? account;
  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  late final int _max = (widget.wallet['withdrawable'] as num?)?.toInt() ?? 0;
  late final int _min = (widget.wallet['minimum'] as num?)?.toInt() ?? 100;
  late final _ctl = TextEditingController(text: _fmt(_max));
  late Json? _account = widget.account;
  int _pesewas = 0;
  bool _busy = false, _done = false;
  String? _error;
  Json? _sent, _newWallet;

  /// One key per withdrawal; kept while retrying the same request after a network drop.
  String? _key;

  @override
  void initState() {
    super.initState();
    _pesewas = _max;
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  static String _fmt(int p) => p % 100 == 0 ? '${p ~/ 100}' : (p / 100).toStringAsFixed(2);

  void _set(int p) {
    HapticFeedback.selectionClick();
    setState(() {
      _pesewas = p;
      _ctl.text = _fmt(p);
      _error = null;
    });
  }

  bool get _all => _pesewas == _max;
  String? get _problem {
    if (_pesewas <= 0) return 'Enter an amount.';
    if (_pesewas > _max) return 'You can withdraw up to ${ghs(_max / 100)} now.';
    if (!_all && _pesewas < _min) return 'The least you can withdraw is ${ghs(_min / 100)}.';
    return null;
  }

  Future<void> _send() async {
    if (_problem != null || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    _key ??= ApiClient.newKey();
    final api = context.read<DjobsApi>();
    try {
      final r = await api.withdraw(amount: _all ? null : _pesewas, key: _key!);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _sent = r['data'] as Json?;
        _newWallet = r['wallet'] as Json?;
        _done = true;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      // Offline: keep the same key so a retry can't send twice. Any answer from the server: new key next time.
      if (!e.offline) _key = null;
      setState(() {
        _busy = false;
        _error = e.offline ? 'No connection. Check your network and tap Withdraw again. You won’t be paid twice.' : e.message;
      });
    }
  }

  Future<void> _changeAccount() async {
    await djPush(context, const PaymentSettingsScreen(artisan: true));
    if (!mounted) return;
    try {
      final r = await context.read<DjobsApi>().getPayoutAccount();
      if (mounted) setState(() => _account = (r['data'] as Json?) ?? r);
    } on ApiException {
      // keep what we had
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, axisAlignment: -1, child: c)),
      child: _done ? _success() : _form(),
    );
  }

  Widget _success() {
    final amount = ((_sent?['amount'] as num?) ?? _pesewas) / 100;
    return Column(
      key: const ValueKey('done'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: SuccessMark(size: 120)),
        const SizedBox(height: 6),
        Text('${ghs(amount)} is on its way', textAlign: TextAlign.center, style: djDisplay(24)),
        const SizedBox(height: 6),
        Text(
          'To ${_sent?['bank'] ?? _sent?['wallet'] ?? _account?['label'] ?? 'your payout account'}. ${_account?['arrives'] ?? 'It usually arrives within minutes.'}',
          textAlign: TextAlign.center,
          style: dj(14, color: DJ.mute, height: 1.45),
        ),
        const SizedBox(height: 20),
        DjButton('Done', onPressed: () => Navigator.pop(context, _newWallet ?? <String, dynamic>{})),
      ],
    );
  }

  Widget _form() {
    final problem = _problem;
    final label = '${_account?['label'] ?? _account?['wallet'] ?? 'No payout account yet'}';
    return Column(
      key: const ValueKey('form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Withdraw', style: djDisplay(26)),
        const SizedBox(height: 4),
        Text('You can withdraw ${ghs(_max / 100)} now.', style: dj(14, color: DJ.mute)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(22), boxShadow: DJ.lift()),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('₵', style: dj(28, weight: 700, color: DJ.mute)),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _ctl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}(\.\d{0,2})?'))],
                  style: djDisplay(38, color: DJ.navy, height: 1.1),
                  cursorColor: DJ.accent,
                  decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                  onChanged: (v) => setState(() {
                    _pesewas = ((double.tryParse(v) ?? 0) * 100).round();
                    _error = null;
                  }),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            DjChip('All · ${ghs(_max / 100)}', active: _all, onTap: () => _set(_max)),
            if (_max >= _min * 2) DjChip('Half', active: _pesewas == (_max / 2).round(), onTap: () => _set((_max / 2).round())),
            for (final c in const [5000, 10000, 20000])
              if (c < _max) DjChip(cedi(c / 100), active: _pesewas == c, onTap: () => _set(c)),
          ],
        ),
        const SizedBox(height: 16),
        DjCard(
          onTap: _busy ? null : _changeAccount,
          child: Row(
            children: [
              IconTile(Symbols.account_balance_wallet_rounded, size: 42, bg: DJ.tealSoft, fg: DJ.teal),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sent to', style: dj(12, color: DJ.mute)),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(15, weight: 750)),
                    if (_account?['arrives'] != null) Text('${_account!['arrives']}', style: dj(12, color: DJ.green, weight: 650)),
                  ],
                ),
              ),
              Text('Change', style: dj(13.5, weight: 750, color: DJ.accent)),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          child: (_error ?? (_ctl.text.isEmpty ? null : problem)) == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Symbols.error_rounded, size: 18, color: DJ.red, fill: 1),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_error ?? problem!, style: dj(13, color: DJ.red, weight: 650, height: 1.4))),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 16),
        DjButton(
          _busy ? 'Sending…' : (problem == null ? 'Withdraw ${ghs(_pesewas / 100)}' : 'Withdraw'),
          icon: Symbols.arrow_outward_rounded,
          loading: _busy,
          onPressed: problem == null && !_busy ? _send : null,
        ),
        const SizedBox(height: 8),
        Text(
          'Each payment can be withdrawn 24 hours after you earn it. Any tax due is taken first.',
          textAlign: TextAlign.center,
          style: dj(12, color: DJ.faint, height: 1.4),
        ),
      ],
    );
  }
}
