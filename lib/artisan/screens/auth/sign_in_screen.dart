import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/auth/sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  bool _show = false;
  String? _error;

  bool get _ok => emailRe.hasMatch(_email.text.trim()) && _pw.text.length >= 6;

  Future<void> _submit() async {
    if (!_ok) return;
    setState(() => _error = null);
    final nav = Navigator.of(context);
    try {
      await context.read<SessionStore>().signIn(_email.text, _pw.text);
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
              child: AutofillGroup(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
                  children: [
                    Text('Welcome back', style: h2Style),
                    const SizedBox(height: 8),
                    Text('Sign in to see job requests near you.', style: leadStyle),
                    const SizedBox(height: 26),
                    GoogleButton(label: 'Continue with Google'),
                    OrDivider(),
                    if (_error != null) ErrorBanner(_error!),
                    DjField(
                      label: 'Email',
                      child: DjInput(
                        controller: _email,
                        hint: 'you@example.com',
                        keyboardType: TextInputType.emailAddress,
                        prefixIcon: Symbols.mail_rounded,
                        autofillHints: const [AutofillHints.email],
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
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        onChanged: (_) => setState(() {}),
                        suffix: IconButton(
                          onPressed: () => setState(() => _show = !_show),
                          icon: Icon(_show ? Symbols.visibility_off_rounded : Symbols.visibility_rounded, color: DJ.mute, size: 21),
                        ),
                      ),
                    ),
                    Tap(
                      onTap: () => setState(() {
                        _email.text = 'kwame@djobs.gh';
                        _pw.text = 'password';
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(14)),
                        child: Row(
                          children: [
                            PersonAvatar(id: 'kwame', initials: 'KM', size: 36),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Demo artisan · Kwame Mensah', style: dj(13.5, weight: 750, color: DJ.teal)),
                                  Text('kwame@djobs.gh · password', style: dj(12.5, color: DJ.teal)),
                                ],
                              ),
                            ),
                            Text('Fill', style: dj(14, weight: 800, color: DJ.teal)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FooterBar(
              child: Column(
                children: [
                  DjButton('Sign in', loading: busy, onPressed: _ok ? _submit : null),
                  const SizedBox(height: 6),
                  Tap(
                    onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const SignUpScreen())),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text.rich(
                        TextSpan(
                          style: dj(14, color: DJ.mute),
                          children: [
                            const TextSpan(text: 'New to D-JOBS? '),
                            TextSpan(
                              text: 'Join as an artisan',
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
