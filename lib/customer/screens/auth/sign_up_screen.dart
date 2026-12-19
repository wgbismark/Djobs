import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/core/auth/ghana_phone.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/auth/auth_widgets.dart';
import 'package:djobs/customer/screens/auth/sign_in_screen.dart';

class SignUpScreen extends StatefulWidget {
  SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  bool _show = false, _agree = true;
  String? _error;

  int get _strength {
    final p = _pw.text;
    var s = 0;
    if (p.length >= 6) s++;
    if (p.length >= 10) s++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[0-9]').hasMatch(p)) s++;
    return s;
  }

  bool get _ok =>
      _name.text.trim().length >= 2 &&
      emailRe.hasMatch(_email.text.trim()) &&
      _phone.text.replaceAll(RegExp(r'\D'), '').length >= 9 &&
      _pw.text.length >= 6 &&
      _agree;

  Future<void> _submit() async {
    if (!_ok) return;
    setState(() => _error = null);
    final nav = Navigator.of(context);
    try {
      await context.read<AuthStore>().signUp(name: _name.text, email: _email.text, phone: _phone.text, password: _pw.text);
      nav.popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthStore>().busy;
    final st = _strength;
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
                    Text('Create your account', style: h2Style),
                    SizedBox(height: 8),
                    Text('Book verified artisans and pay safely by mobile money.', style: leadStyle),
                    SizedBox(height: 26),
                    GoogleButton(label: 'Sign up with Google'),
                    OrDivider(),
                    if (_error != null) ErrorBanner(_error!),
                    DjField(
                      label: 'Full name',
                      child: DjInput(
                        controller: _name,
                        hint: 'e.g. Ama Asante',
                        prefixIcon: Symbols.person_rounded,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: [AutofillHints.name],
                        textInputAction: TextInputAction.next,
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
                        autofillHints: [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    DjField(
                      label: 'Mobile money number',
                      helper: 'Used for MoMo payments and so your artisan can reach you through D-JOBS.',
                      child: Row(
                        children: [
                          Expanded(
                            child: DjInput(
                              controller: _phone,
                              hint: '024 412 7788',
                              keyboardType: TextInputType.phone,
                              autofillHints: [AutofillHints.telephoneNumberNational],
                              inputFormatters: [GhanaPhoneFormatter()],
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                    DjField(
                      label: 'Password',
                      bottom: 10,
                      child: DjInput(
                        controller: _pw,
                        hint: 'At least 6 characters',
                        obscure: !_show,
                        prefixIcon: Symbols.lock_rounded,
                        autofillHints: [AutofillHints.newPassword],
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _submit(),
                        suffix: IconButton(
                          onPressed: () => setState(() => _show = !_show),
                          icon: Icon(_show ? Symbols.visibility_off_rounded : Symbols.visibility_rounded, color: DJ.mute, size: 21),
                        ),
                      ),
                    ),
                    if (_pw.text.isNotEmpty)
                      Row(
                        children: [
                          for (var i = 0; i < 3; i++)
                            Expanded(
                              child: AnimatedContainer(
                                duration: Duration(milliseconds: 250),
                                height: 4,
                                margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < st ? [DJ.red, DJ.gold, DJ.teal][st - 1] : DJ.line),
                              ),
                            ),
                          SizedBox(width: 10),
                          Text(['Too short', 'Okay', 'Good', 'Strong'][st], style: dj(12, weight: 700, color: DJ.mute)),
                        ],
                      ),
                    SizedBox(height: 18),
                    Tap(
                      onTap: () => setState(() => _agree = !_agree),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedContainer(
                            duration: Duration(milliseconds: 150),
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _agree ? DJ.navy : DJ.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _agree ? DJ.navy : DJ.faint, width: 2),
                            ),
                            child: _agree ? Icon(Symbols.check_rounded, size: 16, color: DJ.paper, weight: 700) : null,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: dj(13, color: DJ.mute, height: 1.45),
                                children: [
                                  TextSpan(text: 'I agree to the D-JOBS '),
                                  TextSpan(
                                    text: 'Terms',
                                    style: dj(13, weight: 700, color: DJ.navy),
                                  ),
                                  TextSpan(text: ' and '),
                                  TextSpan(
                                    text: 'Privacy notice',
                                    style: dj(13, weight: 700, color: DJ.navy),
                                  ),
                                  TextSpan(text: '. Marketing messages are optional.'),
                                ],
                              ),
                            ),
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
                  DjButton('Create account', loading: busy, onPressed: _ok ? _submit : null),
                  SizedBox(height: 6),
                  Tap(
                    onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => SignInScreen())),
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: Text.rich(
                        TextSpan(
                          style: dj(14, color: DJ.mute),
                          children: [
                            TextSpan(text: 'Already have an account? '),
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
