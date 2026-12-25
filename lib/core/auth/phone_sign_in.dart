import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/ghana_phone.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Sign up or sign in with a phone number and an SMS code (API: /auth/otp,
/// /auth/verify). New numbers get an account on the first sign-in.
class PhoneSignInScreen extends StatefulWidget {
  const PhoneSignInScreen({super.key, required this.lead, required this.onSignedIn, this.onDemo, this.demoLabel});

  /// The line under the heading, e.g. "Book trusted artisans near you."
  final String lead;

  /// Runs once the server has signed the person in. Throw to show an error.
  final Future<void> Function(Json user, String name) onSignedIn;

  /// The demo account, which needs no server.
  final Future<void> Function()? onDemo;
  final String? demoLabel;

  @override
  State<PhoneSignInScreen> createState() => _PhoneSignInScreenState();
}

enum _Step { phone, code, name, done }

class _PhoneSignInScreenState extends State<PhoneSignInScreen> with SingleTickerProviderStateMixin {
  final _phone = TextEditingController(), _code = TextEditingController(), _name = TextEditingController();
  final _codeFocus = FocusNode();
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));
  _Step _step = _Step.phone;
  bool _busy = false, _back = false;
  String? _error;

  /// The server's words when this number's account is closed (403 on /auth/otp or /auth/verify).
  String? _closed;
  int _wait = 0, _expires = 0;
  Timer? _tick;
  Json? _user;

  String get _digits => GhanaPhone.digits(_phone.text);

  /// 0:23 style, for the resend wait.
  String _waitLabel() => _wait >= 60
      ? '${_wait ~/ 60}:${(_wait % 60).toString().padLeft(2, '0')}'
      : '${_wait}s';
  bool get _phoneOk => GhanaPhone.valid(_phone.text);

  @override
  void dispose() {
    _tick?.cancel();
    _shake.dispose();
    _codeFocus.dispose();
    for (final c in [_phone, _code, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(_Step s) => setState(() {
    _back = s.index < _step.index;
    _step = s;
    _error = null;
  });

  void _countdown(int resend, int expires) {
    _tick?.cancel();
    setState(() {
      _wait = resend;
      _expires = expires;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        if (_wait > 0) _wait--;
        if (_expires > 0) _expires--;
      });
      if (_wait == 0 && _expires == 0) t.cancel();
    });
  }

  String _say(ApiException e) => e.offline ? e.message : (e.fields.isNotEmpty ? e.fields.values.first.first : e.message);

  Future<void> _send() async {
    if (_busy || !_phoneOk || _wait > 0) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _closed = null;
    });
    try {
      final r = await context.read<AccountStore>().requestCode(_digits);
      _code.clear();
      _countdown((r['resend_after'] as num?)?.toInt() ?? 30, (r['expires_in'] as num?)?.toInt() ?? 300);
      if (_step != _Step.code) _go(_Step.code);
      HapticFeedback.lightImpact();
      Future.delayed(const Duration(milliseconds: 450), () => mounted ? _codeFocus.requestFocus() : null);
    } on ApiException catch (e) {
      if (!mounted) return;
      // A closed account: no SMS was sent. Stay on the number and say why.
      setState(() => e.status == 403 ? _closed = e.message : _error = _say(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Back to the number with the closed-account message; nothing to wait for.
  void _showClosed(String message) {
    _tick?.cancel();
    _code.clear();
    setState(() {
      _wait = 0;
      _expires = 0;
      _error = null;
      _closed = message;
    });
    _go(_Step.phone);
  }

  Future<void> _verify(String v) async {
    setState(() => _error = null);
    if (v.length < 6 || _busy) return;
    setState(() => _busy = true);
    final account = context.read<AccountStore>();
    try {
      final user = await account.verify(_digits, v);
      _user = user;
      HapticFeedback.mediumImpact();
      if (account.nameRequired) {
        _go(_Step.name);
      } else {
        await _finish();
      }
    } on ApiException catch (e) {
      if (e.status == 403) {
        HapticFeedback.heavyImpact();
        _showClosed(e.message);
        return;
      }
      HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
      _code.clear();
      setState(() => _error = e.status == 401 || e.status == 422 ? 'That code isn’t right. Check the SMS and try again.' : _say(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    final account = context.read<AccountStore>();
    if (_step == _Step.name) await account.saveName(_name.text);
    setState(() => _busy = true);
    try {
      await widget.onSignedIn(_user!, account.name);
      if (!mounted) return;
      _go(_Step.done);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _say(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _demo() async {
    setState(() => _busy = true);
    await widget.onDemo!();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final still = calm(context);
    return PopScope(
      canPop: _step == _Step.phone,
      onPopInvokedWithResult: (did, _) {
        if (!did && _step == _Step.code) _go(_Step.phone);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              TopBar(
                onBack: _step == _Step.done || _step == _Step.name
                    ? null
                    : () => _step == _Step.code ? _go(_Step.phone) : Navigator.pop(context),
              ),
              Expanded(
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: still ? 0 : 460),
                    switchInCurve: DJ.sheetCurve,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (c, a) {
                      final incoming = c.key == ValueKey(_step);
                      final dx = (_back ? -1.0 : 1.0) * (incoming ? .3 : -.3);
                      return FadeTransition(
                        opacity: CurvedAnimation(parent: a, curve: const Interval(.25, 1)),
                        child: SlideTransition(position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(a), child: c),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: switch (_step) {
                        _Step.phone => _phoneStep(),
                        _Step.code => _codeStep(),
                        _Step.name => _nameStep(),
                        _Step.done => _doneStep(),
                      },
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: DJ.sheetCurve,
                child: switch (_step) {
                  _Step.phone => FooterBar(
                    hairline: false,
                    child: DjButton(
                      !_phoneOk
                          ? 'Enter your 10-digit number'
                          : _wait > 0
                          ? 'Send code in ${_waitLabel()}'
                          : 'Send my code',
                      icon: _phoneOk && _wait > 0 ? Symbols.timer_rounded : null,
                      loading: _busy,
                      onPressed: _phoneOk && _wait == 0 ? _send : null,
                    ),
                  ),
                  _Step.name => FooterBar(
                    hairline: false,
                    child: DjButton('Continue', loading: _busy, onPressed: _name.text.trim().length >= 2 ? _finish : null),
                  ),
                  _ => const SizedBox(width: double.infinity),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorLine() => AnimatedSize(
    duration: const Duration(milliseconds: 240),
    curve: DJ.sheetCurve,
    child: _error == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Symbols.error_rounded, color: DJ.red, size: 20, fill: 1),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: dj(14, weight: 650, color: DJ.red, height: 1.4))),
              ],
            ),
          ),
  );

  Widget _phoneStep() => ListView(
    padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
    children: [
      Reveal(child: Text('What’s your\nphone number?', style: djDisplay(34))),
      const SizedBox(height: 10),
      Reveal(index: 1, child: Text(widget.lead, style: dj(16, color: DJ.mute, height: 1.5))),
      const SizedBox(height: 28),
      Reveal(
        index: 2,
        child: Container(
          height: 64,
          decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(18), boxShadow: DJ.lift()),
          child: Row(
            children: [
              const SizedBox(width: 16),
              const Text('🇬🇭', style: TextStyle(fontSize: 22)),
              Container(width: 1, height: 28, color: DJ.line, margin: const EdgeInsets.symmetric(horizontal: 14)),
              Expanded(
                child: TextField(
                  controller: _phone,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  style: dj(19, weight: 650, spacing: .02),
                  inputFormatters: [GhanaPhoneFormatter()],
                  decoration: InputDecoration(border: InputBorder.none, hintText: '024 123 4567', hintStyle: dj(19, color: DJ.faint)),
                  onChanged: (_) => setState(() {
                    _error = null;
                    _closed = null;
                  }),
                  onSubmitted: (_) => _send(),
                ),
              ),
              AnimatedScale(
                scale: _phoneOk ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                child: Icon(Symbols.check_circle_rounded, color: DJ.teal, fill: 1),
              ),
              const SizedBox(width: 16),
            ],
          ),
        ),
      ),
      // How many digits so far, only while the number is short; the ✓ shows when it's right.
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: DJ.sheetCurve,
        child: _phoneOk || _digits.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 10, left: 6),
                child: Text(
                  '${_digits.length} of 10 digits',
                  style: dj(13, weight: 650, color: DJ.mute),
                ),
              ),
      ),
      _errorLine(),
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: DJ.sheetCurve,
        child: _closed == null
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: DJ.redSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: DJ.red.withValues(alpha: .35)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Symbols.no_accounts_rounded, color: DJ.red, fill: 1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('This account is closed', style: dj(15, weight: 800, color: DJ.red)),
                          const SizedBox(height: 4),
                          Text(_closed!, style: dj(13.5, color: DJ.navy, height: 1.4)),
                          const SizedBox(height: 6),
                          Text('No code was sent. You can use a different number.', style: dj(12.5, color: DJ.mute, height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
      // Came back to fix the number after a code went out: say when another can be sent.
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: DJ.sheetCurve,
        child: _wait == 0
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Icon(Symbols.timer_rounded, size: 20, color: DJ.goldInk),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'A code was just sent. Fix the number if it was wrong; you can send a new code in ${_waitLabel()}.',
                        style: dj(13, color: DJ.goldInk, weight: 650, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
      ),
      const SizedBox(height: 16),
      Reveal(
        index: 3,
        child: Row(
          children: [
            Icon(Symbols.lock_rounded, size: 17, color: DJ.mute),
            const SizedBox(width: 8),
            Expanded(child: Text('No password to remember. New here? This makes your account.', style: dj(13.5, color: DJ.mute, height: 1.4))),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Reveal(
        index: 4,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Symbols.smartphone_rounded, size: 17, color: DJ.mute),
            const SizedBox(width: 8),
            Expanded(child: Text('Use your own phone number. It is how you get your D-JOBS ID and your jobs.', style: dj(13.5, color: DJ.mute, height: 1.4))),
          ],
        ),
      ),
      if (widget.onDemo != null) ...[
        const SizedBox(height: 28),
        Reveal(
          index: 4,
          child: Center(
            child: Tap(
              onTap: _busy ? null : _demo,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text.rich(
                  TextSpan(
                    style: dj(14.5, color: DJ.mute),
                    children: [
                      const TextSpan(text: 'Just looking?  '),
                      TextSpan(text: widget.demoLabel ?? 'Try the demo', style: dj(14.5, weight: 750, color: DJ.teal)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );

  Widget _codeStep() {
    final soon = _expires <= 60 && _expires > 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      children: [
        Text('Enter the code', style: djDisplay(34)),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            style: dj(16, color: DJ.mute, height: 1.5),
            children: [
              const TextSpan(text: 'We sent 6 digits by SMS to '),
              TextSpan(text: _phone.text.trim(), style: dj(16, weight: 750, color: DJ.navy)),
              const TextSpan(text: '.'),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
            onPressed: _busy
                ? null
                : () {
                    _code.clear();
                    setState(() => _error = null);
                    _go(_Step.phone);
                  },
            icon: Icon(Symbols.edit_rounded, size: 17, color: DJ.teal),
            label: Text('Wrong number? Change it', style: dj(14, weight: 750, color: DJ.teal)),
          ),
        ),
        const SizedBox(height: 28),
        AnimatedBuilder(
          animation: _shake,
          builder: (_, c) {
            final v = _shake.value;
            return Transform.translate(offset: Offset(_shake.isAnimating ? 12 * (1 - v) * ((v * 12).floor().isEven ? 1 : -1) : 0, 0), child: c);
          },
          child: GestureDetector(
            onTap: () => _codeFocus.requestFocus(),
            child: Stack(
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i == 3) const SizedBox(width: 10),
                      Expanded(child: _Box(char: i < _code.text.length ? _code.text[i] : null, focused: i == _code.text.length && !_busy, error: _error != null)),
                      if (i != 5 && i != 2) const SizedBox(width: 8),
                    ],
                  ],
                ),
                // The real field sits on top, so paste and SMS autofill work.
                Positioned.fill(
                  child: Opacity(
                    opacity: .02,
                    child: TextField(
                      controller: _code,
                      focusNode: _codeFocus,
                      showCursor: false,
                      readOnly: _busy,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      onChanged: _verify,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        _errorLine(),
        const SizedBox(height: 24),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _busy
              ? Row(
                  key: const ValueKey('busy'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Spinner(size: 20, color: DJ.teal),
                    const SizedBox(width: 10),
                    Text('Checking…', style: dj(15, weight: 650, color: DJ.teal)),
                  ],
                )
              : Center(
                  key: ValueKey(_wait > 0),
                  child: _wait > 0
                      ? Text('Send again in ${_waitLabel()}', style: dj(15, weight: 600, color: DJ.mute))
                      : DjButton('Send a new code', variant: BtnVariant.ghost, height: 44, expand: false, onPressed: _send),
                ),
        ),
        if (soon || _expires == 0) ...[
          const SizedBox(height: 8),
          Center(
            child: Text(_expires == 0 ? 'This code has expired. Send a new one.' : 'This code expires in ${_expires}s.', style: dj(13.5, color: DJ.goldInk)),
          ),
        ],
      ],
    );
  }

  Widget _nameStep() => ListView(
    padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
    children: [
      Reveal(child: Text('You’re in!\nWhat should we\ncall you?', style: djDisplay(34))),
      const SizedBox(height: 10),
      Reveal(index: 1, child: Text('This is how artisans and shops will greet you.', style: dj(16, color: DJ.mute, height: 1.5))),
      const SizedBox(height: 28),
      Reveal(
        index: 2,
        child: DjInput(
          controller: _name,
          hint: 'Your name',
          prefixIcon: Symbols.person_rounded,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          onChanged: (_) => setState(() {}),
        ),
      ),
      _errorLine(),
    ],
  );

  Widget _doneStep() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SuccessMark(size: 170),
        const SizedBox(height: 10),
        Text(context.read<AccountStore>().name.isEmpty ? 'You’re in' : 'Welcome, ${context.read<AccountStore>().name.split(' ').first}', style: djDisplay(30)),
      ],
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.char, required this.focused, required this.error});
  final String? char;
  final bool focused, error;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    height: 64,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: char != null ? DJ.tealSoft : DJ.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: error ? DJ.red : (focused ? DJ.teal : (char != null ? DJ.teal.withValues(alpha: .4) : DJ.line)), width: focused ? 2.2 : 1.5),
      boxShadow: focused ? [BoxShadow(color: DJ.teal.withValues(alpha: .22), blurRadius: 14, spreadRadius: -4)] : null,
    ),
    child: char == null
        ? (focused ? const _Caret() : null)
        : PopIn(key: ValueKey(char), child: Text(char!, style: dj(26, weight: 800))),
  );
}

/// Blinking caret in the box being filled.
class _Caret extends StatefulWidget {
  const _Caret();
  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _c,
    child: Container(width: 2.5, height: 28, color: DJ.teal),
  );
}
