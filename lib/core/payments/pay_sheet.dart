import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

export 'package:djobs/core/payments/payment_rules.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/payments/payment_rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// The networks the app knows how to draw.
const _nets = {
  'mtn': ('MTN MoMo', Color(0xFFFFCC00), Color(0xFF1A1A1A)),
  'telecel': ('Telecel Cash', Color(0xFFE60000), Colors.white),
  'airteltigo': ('AirtelTigo Money', Color(0xFF0033A0), Colors.white),
};

String networkName(String n) => _nets[n]?.$1 ?? (n == 'card' ? 'Card' : n);

/// Ask how to pay [amount] pesewas. Shows only what works right now
/// (/payments/options): the mobile money networks, and card when the partner supports it.
Future<Wallet?> pickWallet(BuildContext context, {required int amount, String title = 'How would you like to pay?', String? note}) async {
  final api = context.read<DjobsApi>();
  final phone = context.read<AccountStore>().phone;
  return showDjSheet<Wallet>(
    context,
    scroll: true,
    builder: (_) => _PickWallet(api: api, phone: phone, amount: amount, title: title, note: note),
  );
}

class _PickWallet extends StatefulWidget {
  const _PickWallet({required this.api, required this.phone, required this.amount, required this.title, this.note});
  final DjobsApi api;
  final String phone, title;
  final String? note;
  final int amount;
  @override
  State<_PickWallet> createState() => _PickWalletState();
}

class _PickWalletState extends State<_PickWallet> {
  late final Future<Json> _options = widget.api.getPaymentOptions();
  String? _net;
  late final _number = TextEditingController(text: _local(widget.phone));

  static String _local(String p) {
    final d = p.replaceAll(RegExp(r'\D'), '');
    return d.startsWith('233') && d.length == 12 ? '0${d.substring(3)}' : d;
  }

  bool get _numberOk => RegExp(r'^0\d{9}$').hasMatch(_number.text.replaceAll(' ', ''));

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Json>(
      future: _options,
      builder: (context, snap) {
        final data = (snap.data?['data'] as Json?) ?? const {};
        final nets = [for (final n in (data['networks'] as List? ?? const [])) '$n'].where(_nets.containsKey).toList();
        final card = data['card'] == true;
        if (snap.hasData && _net == null && nets.isNotEmpty) _net = nets.first;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: djDisplay(24)),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                CountUp(widget.amount / 100, format: (v) => cedi((v * 100).round() / 100), style: djDisplay(34, color: DJ.teal)),
                const SizedBox(width: 8),
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('to pay', style: dj(14, color: DJ.mute))),
              ],
            ),
            if (widget.note != null) ...[
              const SizedBox(height: 4),
              Text(widget.note!, style: dj(13, color: DJ.mute, height: 1.45)),
            ],
            const SizedBox(height: 16),
            if (snap.hasError)
              Text('Couldn’t load the ways to pay. Check your connection and try again.', style: dj(14, color: DJ.red))
            else if (!snap.hasData)
              Padding(padding: const EdgeInsets.all(24), child: Center(child: Spinner()))
            else ...[
              for (final (i, n) in [...nets, if (card) 'card'].indexed)
                Reveal(
                  index: i,
                  from: const Offset(0, 12),
                  child: _NetTile(code: n, selected: _net == n, onTap: () => setState(() => _net = n)),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: _net == null || _net == 'card'
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: DjField(
                          label: '${networkName(_net!)} number',
                          helper: 'You’ll get a prompt on this phone to approve with your PIN.',
                          child: DjInput(
                            controller: _number,
                            hint: '024 123 4567',
                            keyboardType: TextInputType.phone,
                            prefixIcon: Symbols.smartphone_rounded,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              DjButton(
                _net == 'card' ? 'Continue to card payment' : 'Send payment prompt',
                icon: _net == 'card' ? Symbols.credit_card_rounded : Symbols.send_to_mobile_rounded,
                onPressed: _net == null || (_net != 'card' && !_numberOk)
                    ? null
                    : () => Navigator.pop(context, _net == 'card' ? const Wallet.card() : Wallet(_net!, _number.text.replaceAll(' ', ''))),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Symbols.lock_rounded, size: 14, color: DJ.mute),
                  const SizedBox(width: 6),
                  Text('Held safely by D-JOBS until the work is done', style: dj(12, color: DJ.mute)),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _NetTile extends StatelessWidget {
  const _NetTile({required this.code, required this.selected, required this.onTap});
  final String code;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = _nets[code];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Tap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? DJ.tealSoft : DJ.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? DJ.teal : DJ.line, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: n?.$2 ?? DJ.navy, borderRadius: BorderRadius.circular(12)),
                child: n == null
                    ? Icon(Symbols.credit_card_rounded, color: DJ.paper, size: 22)
                    : Text(
                        switch (code) {
                          'mtn' => 'MTN',
                          'telecel' => 'T',
                          _ => 'AT',
                        },
                        style: dj(code == 'mtn' ? 12.5 : 16, weight: 900, color: n.$3),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(networkName(code), style: dj(15, weight: 750)),
                    Text(code == 'card' ? 'Visa or Mastercard, on a secure page' : 'Approve with your MoMo PIN', style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
              AnimatedScale(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                scale: selected ? 1 : 0,
                child: Icon(Symbols.check_circle_rounded, color: DJ.teal, fill: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Starts a payment and follows it. [start] gets the Idempotency-Key: if the request times out
/// it is sent again with the same key, so nobody is charged twice; a new key is made only
/// when the payer chooses "Try again" after it failed or expired. A 409 (a payment is already
/// waiting) and other refusals are thrown as [ApiException] for the caller to show.
/// Returns the final payment, or null if the payer closed the sheet while it was pending.
Future<Json?> runPayment(BuildContext context, Future<Json> Function(String key) start) async {
  while (true) {
    final key = ApiClient.newKey();
    Json? started;
    for (var attempt = 0; started == null; attempt++) {
      try {
        started = await start(key);
      } on ApiException catch (e) {
        if (!e.offline || attempt >= 3) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 << attempt)); // same key
      }
    }
    final p = (started['payment'] as Json?) ?? (started['data'] is Json && (started['data'] as Json).containsKey('status') ? started['data'] as Json : started);
    if (!context.mounted) return null;
    final end = await watchPayment(context, p);
    if (end != null && end['_retry'] == true) continue;
    return end;
  }
}

/// Follows a payment, showing exactly what the server says (message, checking, returned).
/// Opens the card page for card payments. Returns the final payment (with `_retry: true`
/// when the payer chose "Try again"), or null if they closed it early: it carries on.
Future<Json?> watchPayment(BuildContext context, Json payment) {
  final api = context.read<DjobsApi>();
  final url = payment['checkout_url'] as String?;
  if (url != null) launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  return showDjSheet<Json>(context, scroll: true, builder: (_) => _Watch(api: api, payment: payment));
}

class _Watch extends StatefulWidget {
  const _Watch({required this.api, required this.payment});
  final DjobsApi api;
  final Json payment;
  @override
  State<_Watch> createState() => _WatchState();
}

class _WatchState extends State<_Watch> with WidgetsBindingObserver {
  late Json _p = widget.payment;
  Timer? _t;
  final _since = Stopwatch()..start();

  String get _status => '${_p['status']}';
  bool get _done => paymentFinal(_p);
  bool get _ok => paymentOk(_p);
  bool get _returned => _status == 'succeeded' && _p['returned'] == true;
  bool get _retryable => _status == 'failed' || _status == 'expired';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _next();
  }

  void _next() {
    _t?.cancel();
    if (!_done) _t = Timer(paymentPollGap(_since.elapsed), _poll);
  }

  Future<void> _poll() async {
    try {
      final r = await widget.api.getPayment('${_p['id']}');
      if (!mounted) return;
      setState(() => _p = (r['data'] as Json?) ?? r);
    } on ApiException {
      // offline for a moment: keep checking
    }
    if (mounted) _next();
  }

  /// Back from the MoMo prompt or another app: check straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && !_done) _poll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = _p['network'] == 'card';
    final msg = _p['message'] as String?;
    final amount = cedi(((_p['amount'] as num?) ?? 0) / 100);
    return AnimatedSwitcher(
      duration: Duration(milliseconds: calm(context) ? 0 : 360),
      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [?cur]),
      child: Column(
        key: ValueKey(_done ? '$_status$_returned' : 'wait'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Center(
            child: _ok
                ? SuccessMark(size: 96)
                : _done
                ? IconTile(
                    _returned ? Symbols.currency_exchange_rounded : Symbols.error_rounded,
                    size: 72,
                    radius: 36,
                    fg: _returned ? DJ.goldDeep : DJ.red,
                    bg: _returned ? DJ.goldSoft : DJ.redSoft,
                    iconSize: 36,
                    fill: true,
                  )
                : const _PhonePulse(),
          ),
          const SizedBox(height: 16),
          Text(
            _ok
                ? 'Paid'
                : _returned
                ? 'Your money is being returned'
                : _status == 'expired'
                ? 'The payment ran out of time'
                : _done
                ? 'Payment didn’t go through'
                : (card ? 'Finish on the card page' : 'Approve the prompt on your phone'),
            textAlign: TextAlign.center,
            style: djDisplay(24),
          ),
          const SizedBox(height: 8),
          if (_ok ? false : (msg ?? '').isNotEmpty || !_done)
            Text(
              msg ?? (card ? 'We opened a secure page. Come back here when you’re done.' : 'Enter your MoMo PIN to approve $amount. Take your time.'),
              textAlign: TextAlign.center,
              style: dj(14, color: DJ.mute, height: 1.5),
            )
          else if (_ok)
            Text('$amount received. Thank you.', textAlign: TextAlign.center, style: dj(14, color: DJ.mute, height: 1.5)),
          if (!_done && _p['checking'] == true) ...[
            const SizedBox(height: 12),
            DjCard(
              color: DJ.goldSoft,
              child: Row(
                children: [
                  Icon(Symbols.hourglass_top_rounded, color: DJ.goldDeep, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Taking longer than usual. Please don’t pay again: we’re checking.', style: dj(13, color: DJ.goldInk, height: 1.4))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (card && !_done && _p['checkout_url'] != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DjButton('Open the card page again', variant: BtnVariant.secondary, onPressed: () => launchUrl(Uri.parse('${_p['checkout_url']}'), mode: LaunchMode.externalApplication)),
            ),
          if (_retryable)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DjButton('Try again', icon: Symbols.refresh_rounded, onPressed: () => Navigator.pop(context, {..._p, '_retry': true})),
            ),
          DjButton(
            _done ? (_retryable ? 'Not now' : 'Done') : 'Close: we’ll keep checking',
            variant: _done && !_retryable ? BtnVariant.primary : BtnVariant.ghost,
            onPressed: () => Navigator.pop(context, _done ? _p : null),
          ),
        ],
      ),
    );
  }
}

/// A phone that gently buzzes with rings coming off it: "check your phone".
class _PhonePulse extends StatefulWidget {
  const _PhonePulse();
  @override
  State<_PhonePulse> createState() => _PhonePulseState();
}

class _PhonePulseState extends State<_PhonePulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 120,
    height: 120,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final v = _c.value;
        final shake = v < .25 ? (v * 40 % 2 < 1 ? 1.0 : -1.0) * 2.5 : 0.0;
        return Stack(
          alignment: Alignment.center,
          children: [
            for (final d in [0.0, .5])
              Opacity(
                opacity: (1 - ((v + d) % 1)) * .6,
                child: Container(
                  width: 60 + 60 * ((v + d) % 1),
                  height: 60 + 60 * ((v + d) % 1),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DJ.teal, width: 2)),
                ),
              ),
            Transform.translate(
              offset: Offset(shake, 0),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: DJ.tealSoft, shape: BoxShape.circle),
                child: Icon(Symbols.vibration_rounded, color: DJ.teal, size: 30, fill: 1),
              ),
            ),
          ],
        );
      },
    ),
  );
}
