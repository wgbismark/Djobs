import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';

void main() {
  test('Ghana Card numbers format themselves from digits', () {
    expect(GhanaCardFormatter.format(''), 'GHA-');
    expect(GhanaCardFormatter.format('7'), 'GHA-7');
    expect(GhanaCardFormatter.format('712345678'), 'GHA-712345678');
    expect(GhanaCardFormatter.format('7123456789'), 'GHA-712345678-9');
    // Letters, spaces and dashes typed or pasted are ignored; extra digits are dropped.
    expect(GhanaCardFormatter.format('gha 712-345-678 9'), 'GHA-712345678-9');
    expect(GhanaCardFormatter.format('712345678912'), 'GHA-712345678-9');
  });

  test('typing and deleting keep the format', () {
    expect(GhanaCardFormatter().formatEditUpdate(TextEditingValue(text: 'GHA-'), TextEditingValue(text: 'GHA')).text, 'GHA-');
    final f = GhanaCardFormatter();
    TextEditingValue v(String s) => TextEditingValue(text: s);
    expect(f.formatEditUpdate(v('GHA-71234567'), v('GHA-712345678')).text, 'GHA-712345678');
    expect(f.formatEditUpdate(v('GHA-712345678'), v('GHA-7123456789')).text, 'GHA-712345678-9');
    // Backspace over the last digit removes it, and the dash goes with it.
    expect(f.formatEditUpdate(v('GHA-712345678-9'), v('GHA-712345678-')).text, 'GHA-712345678');
  });
}
