import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Appearance: light by default; the person can switch to dark (or follow the phone)
/// and the choice is remembered on this phone.
class ThemeStore extends ChangeNotifier {
  ThemeStore({bool remember = true}) : _remember = remember {
    if (remember) _load();
  }

  final bool _remember;
  static const _key = 'djobs_theme';
  ThemeMode mode = ThemeMode.light;

  bool isDark(BuildContext context) => mode == ThemeMode.dark || (mode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);

  Future<void> _load() async {
    try {
      final v = await const FlutterSecureStorage().read(key: _key);
      final m = ThemeMode.values.where((m) => m.name == v).firstOrNull;
      if (m != null && m != mode) {
        mode = m;
        notifyListeners();
      }
    } catch (_) {
      // No secure storage (tests): stay light.
    }
  }

  void set(ThemeMode m) {
    if (m == mode) return;
    mode = m;
    notifyListeners();
    if (_remember) {
      const FlutterSecureStorage().write(key: _key, value: m.name).catchError((_) {});
    }
  }

  /// Quick toggle used by the sun/moon buttons.
  void toggle(BuildContext context) => set(isDark(context) ? ThemeMode.light : ThemeMode.dark);
}
