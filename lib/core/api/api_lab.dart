import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/api/data_lab.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

enum _S { idle, running, pass, note, fail }

class _Check {
  _Check(this.title, this.call, {this.expect, this.pass = 'Working'});
  final String title, pass;
  final Future<Json> Function(DjobsApi) call;

  /// The refusal that proves it works, e.g. 422 for a bad phone number.
  final int? expect;
  _S state = _S.idle;
  String result = '', detail = '';
  int ms = 0;
}

/// Calls the real server from this phone. Nothing here changes any data,
/// apart from signing in.
class ApiLabScreen extends StatefulWidget {
  const ApiLabScreen({super.key});
  @override
  State<ApiLabScreen> createState() => _ApiLabScreenState();
}

class _ApiLabScreenState extends State<ApiLabScreen> {
  late final DjobsApi _api = context.read<DjobsApi>();
  bool _busy = false, _signedIn = false;
  String _who = '';

  final _open = [
    _Check('Server is up', (a) => a.c.get('/health', auth: false)),
    _Check('Fees and plan prices', (a) => a.getPublicPricing()),
    _Check('ID card check', (a) => a.c.get('/public/verify', query: {'q': 'FA-0000'}, auth: false)),
    _Check('Refuses a wrong phone number', (a) => a.requestSignInCode('123'), expect: 422, pass: 'Refused, as it should'),
    _Check('Keeps strangers out', (a) => a.c.get('/jobs', auth: false), expect: 401, pass: 'Refused, as it should'),
  ];

  final _mine = [
    _Check('My account', (a) => a.getMe()),
    _Check('My bookings', (a) => a.listMyJobs()),
    _Check('Skill suggestions', (a) => a.suggestMatch('My kitchen sink is leaking', category: 'plumbing')),
    _Check('My problem reports', (a) => a.listMyCases()),
    _Check('Plans', (a) => a.getPlans()),
    _Check('Artisan sign-up options', (a) => a.getRegistrationOptions()),
    _Check('Artisan profile', (a) => a.getMyArtisanProfile()),
    _Check('Artisan new jobs', (a) => a.listArtisanJobs('new')),
    _Check('Artisan earnings', (a) => a.artisanEarnings()),
    _Check('Artisan tax', (a) => a.artisanTax()),
    _Check('Training courses', (a) => a.getTraining()),
    _Check('Market shops', (a) => a.listMarketShops()),
    _Check('Shop profile', (a) => a.getMyShop()),
    _Check('Shop products', (a) => a.listMyProducts()),
    _Check('Shop orders', (a) => a.listMyShopOrders()),
    _Check('Shop earnings', (a) => a.getMyShopEarnings()),
  ];

  List<_Check> get _all => [..._open, if (_signedIn) ..._mine];

  @override
  void initState() {
    super.initState();
    _api.c.signedIn.then((v) {
      if (mounted && v) setState(() => _signedIn = true);
    });
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      for (final c in _all) {
        c.state = _S.idle;
      }
    });
    for (final c in _all) {
      if (!mounted) return;
      setState(() => c.state = _S.running);
      final w = Stopwatch()..start();
      try {
        final j = await c.call(_api);
        c
          ..detail = const JsonEncoder.withIndent('  ').convert(j)
          ..state = c.expect == null ? _S.pass : _S.fail
          ..result = c.expect == null ? c.pass : 'The server allowed this, but shouldn’t';
      } on ApiException catch (e) {
        c.detail = '${e.status} ${e.message}${e.fields.isEmpty ? '' : '\n${e.fields}'}';
        if (e.status == c.expect) {
          c
            ..state = _S.pass
            ..result = c.pass;
        } else if (e.status == 403 || e.status == 404) {
          // The server answered; this account just isn't an artisan or shop.
          c
            ..state = _S.note
            ..result = 'Answered: ${e.message}';
        } else {
          c
            ..state = _S.fail
            ..result = e.message;
        }
      } catch (e) {
        c
          ..state = _S.fail
          ..detail = '$e'
          ..result = 'The answer wasn’t in the expected shape';
      }
      c.ms = w.elapsedMilliseconds;
      if (mounted) setState(() {});
    }
    HapticFeedback.mediumImpact();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signIn() async {
    final user = await showDjSheet<Json>(context, builder: (_) => _SignIn(api: _api));
    if (user == null || !mounted) return;
    setState(() {
      _signedIn = true;
      _who = '${user['phone'] ?? ''}';
    });
    _run();
  }

  Future<void> _signOut() async {
    // The whole app signs out, not just this screen.
    await context.read<AccountStore>().signOut();
    if (!mounted) return;
    setState(() {
      _signedIn = false;
      _who = '';
      for (final c in _mine) {
        c.state = _S.idle;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _all.where((c) => c.state.index >= _S.pass.index).length;
    final bad = _all.where((c) => c.state == _S.fail).length;
    final headline = _busy
        ? 'Testing $done of ${_all.length}'
        : done == 0
        ? 'Ready to test'
        : bad == 0
        ? 'All $done answered'
        : '$bad of $done failed';
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'API test', sub: Uri.parse(apiUrl).host, onBack: () => Navigator.pop(context)),
            ClipRect(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: done / _all.length),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 4, color: bad > 0 ? DJ.red : DJ.teal, backgroundColor: DJ.sand),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                children: [
                  Roll(
                    child: Text(headline, key: ValueKey(headline), style: djDisplay(32)),
                  ),
                  SectionLabel('Open to everyone', top: 20),
                  for (final (i, c) in _open.indexed) Reveal(index: i, child: _Row(c)),
                  SectionLabel('Needs sign-in', trailing: _signedIn && _who.isNotEmpty ? Text(_who, style: dj(13, weight: 650, color: DJ.teal)) : null),
                  if (!_signedIn)
                    DjCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Sign in with your phone number to test the ${_mine.length} calls behind it.', style: dj(15, height: 1.5)),
                          const SizedBox(height: 14),
                          DjButton('Sign in', icon: Symbols.sms_rounded, variant: BtnVariant.secondary, onPressed: _busy ? null : _signIn),
                        ],
                      ),
                    )
                  else ...[
                    for (final (i, c) in _mine.indexed) Reveal(index: i, child: _Row(c)),
                    const SizedBox(height: 8),
                    DjButton('See what’s on the server', icon: Symbols.dataset_rounded, variant: BtnVariant.secondary, onPressed: () => djPush(context, const DataLabScreen())),
                    DjButton('Sign out', variant: BtnVariant.ghost, height: 46, onPressed: _busy ? null : _signOut),
                  ],
                ],
              ),
            ),
            FooterBar(
              child: DjButton(done == 0 ? 'Run the tests' : 'Run again', loading: _busy, onPressed: _run),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.c);
  final _Check c;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (c.state) {
      _S.pass => (Symbols.check_circle_rounded, DJ.teal),
      _S.note => (Symbols.info_rounded, DJ.goldDeep),
      _S.fail => (Symbols.error_rounded, DJ.red),
      _ => (Symbols.radio_button_unchecked_rounded, DJ.faint),
    };
    final finished = c.state.index >= _S.pass.index;
    return Tap(
      onTap: !finished
          ? null
          : () => showDjSheet(
              context,
              builder: (_) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.title, style: dj(20, weight: 800)),
                  const SizedBox(height: 12),
                  SelectableText(
                    c.detail.length > 4000 ? '${c.detail.substring(0, 4000)}…' : c.detail,
                    style: djMono(12.5, color: DJ.navy),
                  ),
                ],
              ),
            ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 30,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                transitionBuilder: (w, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: w),
                child: c.state == _S.running
                    ? Spinner(size: 22, color: DJ.teal)
                    : Icon(icon, key: ValueKey(c.state), color: color, fill: finished ? 1 : 0, size: 28),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 240),
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.title, style: dj(15.5, weight: 700)),
                    if (finished) Text(c.result, style: dj(13.5, color: c.state == _S.fail ? DJ.red : DJ.mute, height: 1.35)),
                  ],
                ),
              ),
            ),
            if (finished) Text('${c.ms} ms', style: dj(13, color: DJ.mute, tabular: true)),
          ],
        ),
      ),
    );
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn({required this.api});
  final DjobsApi api;
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _phone = TextEditingController(), _code = TextEditingController();
  bool _sent = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_sent) {
        await widget.api.requestSignInCode(_phone.text.trim());
        if (mounted) setState(() => _sent = true);
      } else {
        final user = await widget.api.verifySignInCode(_phone.text.trim(), _code.text.trim());
        if (mounted) return Navigator.pop(context, user);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.fields.isEmpty ? e.message : e.fields.values.first.first);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 320),
    curve: DJ.sheetCurve,
    alignment: Alignment.topCenter,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_sent ? 'Enter the code' : 'Your phone number', style: djDisplay(26)),
        const SizedBox(height: 6),
        Text(
          _sent ? 'Sent by SMS to ${_phone.text}.' : 'The D-JOBS server will text you a code, and make an account if you’re new.',
          style: dj(15, color: DJ.mute, height: 1.5),
        ),
        const SizedBox(height: 18),
        DjInput(
          key: ValueKey(_sent),
          controller: _sent ? _code : _phone,
          hint: _sent ? '6 digits' : '024 123 4567',
          keyboardType: _sent ? TextInputType.number : TextInputType.phone,
          autofillHints: [_sent ? AutofillHints.oneTimeCode : AutofillHints.telephoneNumber],
          error: _error,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 18),
        DjButton(
          _sent ? 'Sign in' : 'Text me a code',
          loading: _busy,
          onPressed: (_sent ? RegExp(r'^\d{6}$').hasMatch(_code.text.trim()) : _phone.text.replaceAll(RegExp(r'\D'), '').length >= 9) ? _go : null,
        ),
        if (_sent)
          DjButton(
            'Use a different number',
            variant: BtnVariant.ghost,
            height: 46,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _sent = false;
                    _error = null;
                    _code.clear();
                  }),
          ),
      ],
    ),
  );
}
