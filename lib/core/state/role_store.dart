import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:djobs/core/auth/account.dart';

/// Which side of D-JOBS is open: customer, artisan or shop.
/// `null` means the person hasn't picked yet (shows the role chooser).
enum AppRole { customer, artisan, shop }

class RoleStore extends ChangeNotifier {
  AppRole? role;

  static const _key = 'last_side';
  String? _saved;
  bool _restored = false, _wasIn = false;

  /// The saved side has been read (the splash waits for it, so the chooser never flashes).
  bool loaded = false;

  /// Signed in last time: open that side again. Signing out goes back to the chooser.
  void follow(AccountStore account) {
    const FlutterSecureStorage().read(key: _key).then((v) => _saved = v, onError: (Object _) => null).whenComplete(() {
      loaded = true;
      _apply(account);
      notifyListeners();
    });
    account.addListener(() => _apply(account));
  }

  void _apply(AccountStore a) {
    final signedIn = a.user != null;
    if (_wasIn && !signedIn) clear();
    _wasIn = signedIn;
    if (!loaded || !a.settled || _restored) return;
    _restored = true;
    if (signedIn && role == null) set(AppRole.values.where((r) => r.name == _saved).firstOrNull);
  }

  void set(AppRole? r) {
    if (r == role) return;
    role = r;
    notifyListeners();
    final s = const FlutterSecureStorage();
    (r == null ? s.delete(key: _key) : s.write(key: _key, value: r.name)).catchError((Object _) {});
  }

  /// Back to the "who are you?" chooser.
  void clear() => set(null);
}
