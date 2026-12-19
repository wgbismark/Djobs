import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/payments/pay_sheet.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/tracking/tracking_screen.dart';

const momoNetworks = [
  ('MTN MoMo', 'MTN', Color(0xFFFFCB05), Color(0xFF1A1A1A)),
  ('Telecel Cash', 'TEL', Color(0xFFE2231A), Colors.white),
  ('AirtelTigo Money', 'AT', Color(0xFF0B4EA2), Colors.white),
];

class PaymentScreen extends StatefulWidget {
  PaymentScreen({super.key});
  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String _net = 'MTN MoMo';
  late final _phone = TextEditingController(text: context.read<AuthStore>().user?.phone ?? '');

  bool _busy = false;

  bool get _phoneOk => _phone.text.replaceAll(RegExp(r'\D'), '').length >= 9;

  Future<void> _payLive(JobStore store, Bid bid) async {
    final wallet = Wallet(switch (_net) {
      'Telecel Cash' => 'telecel',
      'AirtelTigo Money' => 'airteltigo',
      _ => 'mtn',
    }, _phone.text.replaceAll(RegExp(r'\D'), ''));
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final done = await runPayment(context, (key) => store.acceptLive(bid, wallet, key: key));
      if (!mounted) return;
      if (done == null) {
        // Closed while pending: the store keeps checking and books it when approved.
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('We’ll keep checking your payment. You can leave this screen.')));
        return;
      }
      if (!paymentOk(done)) return;
      // Paid: take the booked job from the server (never call accept again).
      await store.reloadOpen();
      if (!mounted) return;
      if (store.job?.status == JobStatus.open) store.accept(bid, _net);
      store.followLive();
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => ConfirmedScreen()), (r) => r.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 409) {
        // Booked with another artisan, or cancelled: show where it is now.
        await store.reloadOpen();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message.isNotEmpty ? e.message : 'This request was already booked or cancelled.')));
        Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pay(num total) {
    final store = context.read<JobStore>();
    final bid = store.job!.bids.firstWhere((b) => b.artisanId == store.pickedArtisan);
    if (bid.artisanId.startsWith('live:')) {
      _payLive(store, bid);
      return;
    }
    final auth = context.read<AuthStore>();
    if (auth.user!.phone.isEmpty) auth.updatePhone(_phone.text.trim());
    showDjSheet(
      context,
      builder: (ctx) => _MomoPrompt(
        network: _net,
        phone: _phone.text.trim(),
        total: total,
        onApproved: () {
          store.accept(bid, _net);
          Navigator.of(ctx).pop();
          Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => ConfirmedScreen()), (r) => r.isFirst);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final a = artisanById(store.pickedArtisan ?? 'kwame');
    final bid = store.job?.bids.where((b) => b.artisanId == a.id).firstOrNull;
    final est = bid?.estimate ?? a.price;
    // The server's numbers for real estimates; 5% only for demo ones.
    final fee = bid?.serviceFee ?? serviceFeeOn(est);
    final total = bid?.total ?? est + fee;
    final needPhone = (context.watch<AuthStore>().user?.phone ?? '').isEmpty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Confirm & pay', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  DjCard(
                    child: Row(
                      children: [
                        PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 44),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, style: dj(15.5, weight: 750)),
                              Text('${a.trade} · ${bid?.eta ?? a.eta}', style: dj(12.5, color: DJ.mute)),
                            ],
                          ),
                        ),
                        VerifiedPill(),
                      ],
                    ),
                  ),
                  SectionLabel('Pay with mobile money'),
                  for (final n in momoNetworks)
                    Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: DjCard(
                        padding: EdgeInsets.all(14),
                        border: _net == n.$1 ? DJ.navy : null,
                        borderWidth: _net == n.$1 ? 2 : 1,
                        onTap: () => setState(() => _net = n.$1),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: n.$3, borderRadius: BorderRadius.circular(9)),
                              child: Text(n.$2, style: dj(10, weight: 850, color: n.$4)),
                            ),
                            SizedBox(width: 12),
                            Expanded(child: Text(n.$1, style: dj(15, weight: 650))),
                            _Radio(on: _net == n.$1),
                          ],
                        ),
                      ),
                    ),
                  if (needPhone) ...[
                    SizedBox(height: 8),
                    DjField(
                      label: 'MoMo number',
                      bottom: 0,
                      child: DjInput(
                        controller: _phone,
                        hint: '024 412 7788',
                        keyboardType: TextInputType.phone,
                        prefixIcon: Symbols.call_rounded,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                  SectionLabel('Payment summary'),
                  DjCard(
                    child: Column(
                      children: [
                        MoneyRow('Estimated fee · ${a.first}', ghs(est)),
                        MoneyRow('Service fee (5%)', ghs(fee), muted: true),
                        DashedDivider(),
                        MoneyRow('Held in escrow today', ghs(total), strong: true),
                      ],
                    ),
                  ),
                  SizedBox(height: 14),
                  for (final (icon, text) in [
                    (Symbols.tune_rounded, 'This is an estimate. After inspecting, ${a.first} may update the fee — nothing changes without your approval.'),
                    (Symbols.lock_rounded, 'Money is only released to your artisan when you confirm the job is done.'),
                    (
                      Symbols.local_shipping_rounded,
                      'If you cancel after ${a.first} has set off, a call-out fee (transport + ₵$calloutInconvenience inconvenience) is paid from escrow. The rest is refunded.',
                    ),
                  ])
                    Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 18, color: DJ.teal),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(text, style: dj(13, color: DJ.mute, height: 1.45)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            FooterBar(
              child: store.paymentWaiting
                  ? DjButton(
                      'Payment waiting · check it',
                      icon: Symbols.hourglass_top_rounded,
                      variant: BtnVariant.secondary,
                      onPressed: () => watchPayment(context, store.pendingPayment!),
                    )
                  : DjButton(
                      _busy ? 'Sending the prompt…' : 'Pay ${ghs(total)} into escrow',
                      icon: Symbols.lock_rounded,
                      loading: _busy,
                      onPressed: !_busy && bid != null && (!needPhone || _phoneOk) && (store.job?.real != true || store.canPay) ? () => _pay(total) : null,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Duration(milliseconds: 150),
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: on ? DJ.navy : DJ.faint, width: 2),
    ),
    alignment: Alignment.center,
    child: AnimatedScale(
      scale: on ? 1 : 0,
      duration: Duration(milliseconds: 150),
      child: Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: DJ.navy, shape: BoxShape.circle),
      ),
    ),
  );
}

/// SIM: MoMo approval prompt. Production: aggregator collection + webhook.
class _MomoPrompt extends StatefulWidget {
  const _MomoPrompt({required this.network, required this.phone, required this.total, required this.onApproved});
  final String network, phone;
  final num total;
  final VoidCallback onApproved;
  @override
  State<_MomoPrompt> createState() => _MomoPromptState();
}

class _MomoPromptState extends State<_MomoPrompt> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Column(
        children: [
          PopIn(
            child: IconTile(Symbols.error_rounded, size: 64, radius: 20, bg: DJ.redSoft, fg: DJ.red, fill: true),
          ),
          SizedBox(height: 14),
          Text('Payment didn’t go through', style: dj(20, weight: 800)),
          SizedBox(height: 8),
          Text(
            'Your payment didn’t go through. No charge was completed. Please try again or choose another payment method.',
            textAlign: TextAlign.center,
            style: dj(14.5, color: DJ.mute, height: 1.5),
          ),
          SizedBox(height: 20),
          DjButton('Try again', onPressed: () => setState(() => _failed = false)),
        ],
      );
    }
    return Column(
      children: [
        IconTile(Symbols.phone_iphone_rounded, size: 64, radius: 20, bg: DJ.goldSoft, fg: Color(0xFF8A5A10)),
        SizedBox(height: 14),
        Text('Approve on your phone', style: dj(20, weight: 800)),
        SizedBox(height: 8),
        Text.rich(
          TextSpan(
            style: dj(14.5, color: DJ.mute, height: 1.5),
            children: [
              TextSpan(text: 'A ${widget.network} prompt for '),
              TextSpan(
                text: ghs(widget.total),
                style: dj(14.5, weight: 750, color: DJ.navy),
              ),
              TextSpan(text: ' has been sent to ${widget.phone}. Enter your PIN to approve.'),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Spinner(size: 16),
            SizedBox(width: 10),
            Text('Waiting for approval…', style: dj(13.5, color: DJ.mute)),
          ],
        ),
        SizedBox(height: 20),
        DjButton('Simulate: PIN approved', icon: Symbols.check_rounded, onPressed: widget.onApproved),
        SizedBox(height: 10),
        DjButton('Simulate: payment declined', variant: BtnVariant.danger, onPressed: () => setState(() => _failed = true)),
      ],
    );
  }
}

class ConfirmedScreen extends StatelessWidget {
  ConfirmedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final job = store.job!;
    final a = artisanById(job.artisanId!);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(24, 40, 24, 20),
                children: [
                  Center(
                    child: PopIn(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Illo(Img.illoConfirmed, height: 150, icon: Symbols.celebration_rounded, tint: Colors.transparent, iconColor: Colors.transparent),
                          Container(
                            width: 96,
                            height: 96,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: DJ.navy, borderRadius: BorderRadius.circular(30)),
                            child: DjMark(size: 60, fg: DJ.paper),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  Text('Booking confirmed', textAlign: TextAlign.center, style: djDisplay(28, weight: 800, width: 104)),
                  SizedBox(height: 8),
                  Text(
                    '${ghs(job.paid)} is held safely in escrow. ${a.first} has been notified and will head to you ${a.avail}.',
                    textAlign: TextAlign.center,
                    style: dj(15.5, color: DJ.mute, height: 1.5),
                  ),
                  SizedBox(height: 24),
                  DjCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text('Payment receipt', style: dj(15, weight: 800))),
                            Text(job.id, style: djMono(12, color: DJ.mute)),
                          ],
                        ),
                        SizedBox(height: 10),
                        MoneyRow('Artisan', a.name),
                        MoneyRow('Estimated fee', ghs(job.estimate)),
                        MoneyRow('Paid with', job.network),
                        MoneyRow('Held in escrow', ghs(job.paid), strong: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FooterBar(
              hairline: false,
              child: DjButton('Track booking', onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TrackingScreen()))),
            ),
          ],
        ),
      ),
    );
  }
}
