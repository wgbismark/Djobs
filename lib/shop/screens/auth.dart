import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/shop/state/shop_store.dart';

class ShopWelcome extends StatefulWidget {
  const ShopWelcome({super.key});
  @override
  State<ShopWelcome> createState() => _ShopWelcomeState();
}

class _ShopWelcomeState extends State<ShopWelcome> with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: DJ.ink,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Slow drift over the photo.
            AnimatedBuilder(
              animation: _drift,
              builder: (_, child) =>
                  Transform.scale(scale: 1.06 + .08 * Curves.easeInOut.transform(_drift.value), alignment: Alignment.topCenter, child: child),
              child: SmartImage(Img.category('plumbing'), fallback: const ColoredBox(color: DJ.brandTeal)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .3, .62],
                  colors: [Color(0xB30A2430), Color(0x660A2430), DJ.ink],
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, pad.top + 20, 24, pad.bottom + 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (box.maxHeight - pad.vertical - 40).clamp(0, double.infinity)),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DjLogo(size: 34, dark: true),
                        const SizedBox(height: 140),
                        const Spacer(),
                        Reveal(
                          child: Text('Your counter,\nopen to every\nartisan nearby.', style: djDisplay(38, color: DJ.cream, height: 1.04)),
                        ),
                        const SizedBox(height: 14),
                        Reveal(
                          index: 2,
                          child: Text(
                            'Verified artisans order from your stock. You’re paid to MoMo twice a day.',
                            style: dj(16, color: DJ.cream.withValues(alpha: .8), height: 1.5),
                          ),
                        ),
                        const SizedBox(height: 26),
                        Reveal(
                          index: 3,
                          child: DjButton('Sell on D-JOBS', variant: BtnVariant.gold, onPressed: () => _signIn(context)),
                        ),
                        const SizedBox(height: 10),
                        Reveal(
                          index: 4,
                          child: DjButton(
                            'Sign in to my shop',
                            variant: BtnVariant.secondaryDark,
                            onPressed: () => _signIn(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: Tap(
                            onTap: () => context.read<RoleStore>().clear(),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Text('Not a shop? Choose again', style: dj(14, weight: 650, color: DJ.cream.withValues(alpha: .8))),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _signIn(BuildContext context) => openSignIn(
  context,
  lead: 'Sell to verified artisans near you.',
  enter: enterShop,
  demo: () async => context.read<ShopStore>().signIn(ShopStore.demoPhone),
  demoLabel: 'Look around the demo shop',
);

/// Phone number, then the six-digit SMS code (API: POST /auth/otp, /auth/verify).
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key, this.returning = false});
  final bool returning;
  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> with SingleTickerProviderStateMixin {
  final _phone = TextEditingController(), _code = TextEditingController();
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool _sent = false;
  String? _error;

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '');
  bool get _ok => _digits.length == 10 && _digits.startsWith('0');

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _back() => setState(() {
    _sent = false;
    _error = null;
    _code.clear();
  });

  void _verify(String v) {
    setState(() => _error = null);
    if (v.length < 6) return;
    if (v != ShopStore.demoCode) {
      HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
      _code.clear();
      setState(() => _error = 'That code isn’t right. Check the SMS and try again.');
      return;
    }
    final store = context.read<ShopStore>();
    Navigator.of(context).popUntil((r) => r.isFirst);
    store.signIn(_phone.text);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_sent,
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              TopBar(onBack: () => _sent ? _back() : Navigator.pop(context)),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 360),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(.12, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: DJ.sheetCurve)),
                      child: c,
                    ),
                  ),
                  child: _sent ? _codeStep() : _phoneStep(),
                ),
              ),
              if (!_sent)
                FooterBar(
                  hairline: false,
                  child: DjButton('Send my code', onPressed: _ok ? () => setState(() => _sent = true) : null),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneStep() => ListView(
    key: const ValueKey('phone'),
    padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
    children: [
      Text(widget.returning ? 'Welcome back' : 'What’s your number?', style: djDisplay(30)),
      const SizedBox(height: 8),
      Text('We’ll text you a six-digit code.', style: dj(15.5, color: DJ.mute)),
      const SizedBox(height: 26),
      DjInput(
        controller: _phone,
        hint: '024 123 4567',
        keyboardType: TextInputType.phone,
        prefixIcon: Symbols.call_rounded,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      Tap(
        onTap: () => setState(() => _phone.text = ShopStore.demoPhone),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              IconTile(Symbols.storefront_rounded, bg: DJ.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Demo shop · Abossey Okai Plumbing', style: dj(13.5, weight: 750, color: DJ.teal)),
                    Text('Any other number starts a new application', style: dj(12.5, color: DJ.teal)),
                  ],
                ),
              ),
              Text('Fill', style: dj(14, weight: 800, color: DJ.teal)),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _codeStep() => ListView(
    key: const ValueKey('code'),
    padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
    children: [
      Text('Enter the code', style: djDisplay(30)),
      const SizedBox(height: 8),
      Text('Sent to ${_phone.text}. For this demo it’s ${ShopStore.demoCode}.', style: dj(15.5, color: DJ.mute, height: 1.5)),
      const SizedBox(height: 26),
      AnimatedBuilder(
        animation: _shake,
        builder: (_, c) {
          final x = _shake.isAnimating ? 9 * (1 - _shake.value) * ((_shake.value * 10).floor().isEven ? 1 : -1) : 0.0;
          return Transform.translate(offset: Offset(x, 0), child: c);
        },
        child: Stack(
          children: [
            Row(
              children: [
                for (var i = 0; i < 6; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 60,
                      margin: EdgeInsets.only(right: i == 5 ? 0 : 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: DJ.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _error != null ? DJ.red : (i == _code.text.length ? DJ.teal : DJ.line),
                          width: i == _code.text.length ? 2 : 1.5,
                        ),
                      ),
                      child: i < _code.text.length
                          ? PopIn(
                              key: ValueKey('$i${_code.text[i]}'),
                              child: Text(_code.text[i], style: dj(24, weight: 800)),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            // The real field sits invisibly on top, so SMS autofill works.
            Positioned.fill(
              child: Opacity(
                opacity: .02,
                child: TextField(
                  controller: _code,
                  autofocus: true,
                  showCursor: false,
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
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        child: _error == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: dj(13.5, weight: 650, color: DJ.red)),
              ),
      ),
    ],
  );
}
