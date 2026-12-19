import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/auth/auth_widgets.dart';
import 'package:djobs/customer/screens/auth/sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  SignInScreen({super.key});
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
      await context.read<AuthStore>().signIn(_email.text, _pw.text);
      nav.popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _forgot() {
    final c = TextEditingController(text: _email.text);
    showDjSheet(
      context,
      builder: (ctx) {
        var sent = false;
        return StatefulBuilder(
          builder: (ctx, set) {
            if (sent) {
              return Column(
                children: [
                  PopIn(
                    child: IconTile(Symbols.mark_email_read_rounded, size: 64, radius: 20, bg: DJ.tealSoft, fg: DJ.teal),
                  ),
                  SizedBox(height: 14),
                  Text('Check your inbox', style: dj(20, weight: 800)),
                  SizedBox(height: 8),
                  Text(
                    'We sent a reset link to ${c.text}.',
                    textAlign: TextAlign.center,
                    style: dj(14.5, color: DJ.mute, height: 1.5),
                  ),
                  SizedBox(height: 20),
                  DjButton('Done', onPressed: () => Navigator.pop(ctx)),
                ],
              );
            }
            final busy = ctx.watch<AuthStore>().busy;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reset your password', style: dj(20, weight: 800)),
                SizedBox(height: 6),
                Text('Enter your email and we’ll send you a link to set a new password.', style: dj(14.5, color: DJ.mute, height: 1.5)),
                SizedBox(height: 16),
                DjInput(
                  controller: c,
                  hint: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Symbols.mail_rounded,
                  onChanged: (_) => set(() {}),
                ),
                SizedBox(height: 16),
                DjButton(
                  'Send reset link',
                  loading: busy,
                  onPressed: emailRe.hasMatch(c.text.trim())
                      ? () async {
                          await ctx.read<AuthStore>().resetPassword(c.text);
                          set(() => sent = true);
                        }
                      : null,
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthStore>().busy;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.pop(context)),
            Expanded(
              child: AutofillGroup(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(22, 6, 22, 24),
                  children: [
                    Text('Welcome back', style: h2Style),
                    SizedBox(height: 8),
                    Text('Sign in to book and track your home jobs.', style: leadStyle),
                    SizedBox(height: 26),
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
                        textInputAction: TextInputAction.next,
                        autofillHints: [AutofillHints.email],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DjField(
                      label: 'Password',
                      bottom: 8,
                      child: DjInput(
                        controller: _pw,
                        hint: 'At least 6 characters',
                        obscure: !_show,
                        prefixIcon: Symbols.lock_rounded,
                        autofillHints: [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        onChanged: (_) => setState(() {}),
                        suffix: IconButton(
                          onPressed: () => setState(() => _show = !_show),
                          icon: Icon(_show ? Symbols.visibility_off_rounded : Symbols.visibility_rounded, color: DJ.mute, size: 21),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Tap(
                        onTap: _forgot,
                        child: Padding(
                          padding: EdgeInsets.all(6),
                          child: Text('Forgot password?', style: dj(14, weight: 700, color: DJ.teal)),
                        ),
                      ),
                    ),
                    SizedBox(height: 18),
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          Icon(Symbols.science_rounded, color: DJ.teal, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text('Demo account: ama@djobs.gh · password', style: dj(13, weight: 600, color: DJ.teal)),
                          ),
                          Tap(
                            onTap: () => setState(() {
                              _email.text = 'ama@djobs.gh';
                              _pw.text = 'password';
                            }),
                            child: Text('Fill', style: dj(13, weight: 800, color: DJ.teal)),
                          ),
                        ],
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
                  SizedBox(height: 6),
                  Tap(
                    onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => SignUpScreen())),
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: Text.rich(
                        TextSpan(
                          style: dj(14, color: DJ.mute),
                          children: [
                            TextSpan(text: 'New to D-JOBS? '),
                            TextSpan(
                              text: 'Create an account',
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
