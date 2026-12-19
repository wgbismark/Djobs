import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/auth/sign_in_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  bool _show = false;
  String? _error;

  bool get _ok =>
      _name.text.trim().length >= 2 && emailRe.hasMatch(_email.text.trim()) && _phone.text.replaceAll(RegExp(r'\D'), '').length >= 9 && _pw.text.length >= 6;

  Future<void> _submit() async {
    if (!_ok) return;
    setState(() => _error = null);
    final nav = Navigator.of(context);
    try {
      await context.read<SessionStore>().signUp(name: _name.text, email: _email.text, phone: _phone.text, password: _pw.text);
      nav.popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<SessionStore>().busy;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
                children: [
                  Text('Join as an artisan', style: h2Style),
                  const SizedBox(height: 8),
                  Text('Create your account, then we’ll verify your Ghana Card and skills.', style: leadStyle),
                  const SizedBox(height: 26),
                  GoogleButton(label: 'Sign up with Google'),
                  OrDivider(),
                  if (_error != null) ErrorBanner(_error!),
                  DjField(
                    label: 'Full name (as on Ghana Card)',
                    child: DjInput(
                      controller: _name,
                      hint: 'e.g. Kwame Mensah',
                      prefixIcon: Symbols.person_rounded,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  DjField(
                    label: 'Email',
                    child: DjInput(
                      controller: _email,
                      hint: 'you@example.com',
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: Symbols.mail_rounded,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  DjField(
                    label: 'MoMo number for payouts',
                    helper: 'Your earnings are sent here.',
                    child: DjInput(
                      controller: _phone,
                      hint: '024 555 0127',
                      keyboardType: TextInputType.phone,
                      prefixIcon: Symbols.call_rounded,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')), LengthLimitingTextInputFormatter(13)],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  DjField(
                    label: 'Password',
                    child: DjInput(
                      controller: _pw,
                      hint: 'At least 6 characters',
                      obscure: !_show,
                      prefixIcon: Symbols.lock_rounded,
                      onChanged: (_) => setState(() {}),
                      suffix: IconButton(
                        onPressed: () => setState(() => _show = !_show),
                        icon: Icon(_show ? Symbols.visibility_off_rounded : Symbols.visibility_rounded, color: DJ.mute, size: 21),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            FooterBar(
              child: Column(
                children: [
                  DjButton('Create account', loading: busy, onPressed: _ok ? _submit : null),
                  const SizedBox(height: 6),
                  Tap(
                    onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const SignInScreen())),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text.rich(
                        TextSpan(
                          style: dj(14, color: DJ.mute),
                          children: [
                            const TextSpan(text: 'Already verified? '),
                            TextSpan(
                              text: 'Sign in',
                              style: dj(14, weight: 700, color: DJ.navy),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
