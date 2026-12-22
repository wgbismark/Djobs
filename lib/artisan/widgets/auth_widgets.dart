import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

const _googleG =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 13 4 4 13 4 24s9 20 20 20 20-9 20-20c0-1.3-.1-2.4-.4-3.5z"/>'
    '<path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z"/>'
    '<path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z"/>'
    '<path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z"/>'
    '</svg>';

class GoogleButton extends StatelessWidget {
  GoogleButton({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<SessionStore>();
    return Tap(
      onTap: auth.busy
          ? null
          : () async {
              final nav = Navigator.of(context);
              final ok = await context.read<SessionStore>().google();
              if (ok) nav.popUntil((r) => r.isFirst);
            },
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: DJ.white,
          borderRadius: BorderRadius.circular(DJ.rButton),
          border: Border.all(color: DJ.line, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.string(_googleG, width: 20, height: 20),
            SizedBox(width: 12),
            Text(label, style: dj(16, weight: 650)),
          ],
        ),
      ),
    );
  }
}

class OrDivider extends StatelessWidget {
  OrDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Row(
      children: [
        Expanded(child: Divider(color: DJ.line)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('or', style: dj(13, weight: 600, color: DJ.faint)),
        ),
        Expanded(child: Divider(color: DJ.line)),
      ],
    ),
  );
}

class ErrorBanner extends StatelessWidget {
  ErrorBanner(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Rise(
    child: Container(
      margin: EdgeInsets.only(bottom: 18),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: DJ.red, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(message, style: dj(13.5, weight: 600, color: DJ.red, height: 1.4)),
          ),
        ],
      ),
    ),
  );
}

class RegistrationContinueHint extends StatelessWidget {
  const RegistrationContinueHint({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Symbols.info_rounded, size: 17, color: DJ.goldDeep),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'To continue: $message',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: dj(12, weight: 650, color: DJ.mute, height: 1.35),
          ),
        ),
      ],
    ),
  );
}

final emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

TextStyle get h2Style => djDisplay(28, weight: 800, width: 104, height: 1.1);
TextStyle get leadStyle => dj(15.5, color: DJ.mute, height: 1.5);
