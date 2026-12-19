import 'package:flutter/services.dart';

/// Ghana phone numbers the way people write them: `024 123 4567`.
/// D-JOBS is Ghana only, so there is no +233 to type: a pasted +233 or 233 becomes 0,
/// and a number typed without its 0 (24…) gets one.
class GhanaPhone {
  /// Up to 10 digits starting with 0.
  static String digits(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('233')) d = d.substring(3);
    if (d.isNotEmpty && !d.startsWith('0')) d = '0$d';
    return d.length > 10 ? d.substring(0, 10) : d;
  }

  /// `024 123 4567` (grouped as it is typed).
  static String format(String raw) {
    final d = digits(raw);
    if (d.length <= 3) return d;
    if (d.length <= 6) return '${d.substring(0, 3)} ${d.substring(3)}';
    return '${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
  }

  /// A full number: 0 and 9 more digits.
  static bool valid(String raw) => RegExp(r'^0\d{9}$').hasMatch(digits(raw));
}

class GhanaPhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var text = GhanaPhone.format(newValue.text);
    // Backspace over a space removes the digit before it.
    if (newValue.text.length < oldValue.text.length && text == oldValue.text) {
      final d = GhanaPhone.digits(oldValue.text);
      text = GhanaPhone.format(d.substring(0, d.length - 1));
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
