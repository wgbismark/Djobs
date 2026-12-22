import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';

/// Tokens kept in the phone's keystore, so sign-in survives a restart.
class SecureTokenStore implements TokenStore {
  static const _s = FlutterSecureStorage();
  final _fallback = MemoryTokenStore(); // where there is no keystore (tests)

  @override
  Future<String?> read(String key) async {
    try {
      return await _s.read(key: 'djobs_$key');
    } catch (_) {
      return _fallback.read(key);
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      await (value == null
          ? _s.delete(key: 'djobs_$key')
          : _s.write(key: 'djobs_$key', value: value));
    } catch (_) {
      await _fallback.write(key, value);
    }
  }
}

/// The person signed in to the D-JOBS server (phone + SMS code), shared by
/// the customer, artisan and shop sides.
class AccountStore extends ChangeNotifier {
  AccountStore(this.api) {
    api.c.onSignedOut = () {
      user = null;
      notifyListeners();
    };
  }
  final DjobsApi api;

  /// From POST /auth/verify or GET /me.
  Json? user;
  void notify() => notifyListeners();

  /// The name to show, saved on this phone. The API has nowhere to store it yet.
  String? localName;

  bool restoring = false;

  /// The saved sign-in (if any) has been checked; the splash can lift.
  bool settled = false;

  String get name => (user?['name'] as String?)?.trim().isNotEmpty == true
      ? user!['name'] as String
      : (localName ?? '');
  String get phone => (user?['phone'] as String?) ?? '';

  /// Picks up a sign-in from an earlier launch.
  Future<void> restore() async {
    if (!await api.c.signedIn) {
      settled = true;
      notifyListeners();
      return;
    }
    restoring = true;
    notifyListeners();
    try {
      user = (await api.getMe())['user'] as Json;
      localName = await api.c.store.read('name');
    } on ApiException catch (e) {
      if (e.signedOut) await api.c.clearTokens();
    } finally {
      restoring = false;
      settled = true;
      notifyListeners();
    }
  }

  Future<Json> requestCode(String phone) => api.requestSignInCode(phone);

  Future<Json> verify(String phone, String code) async {
    user = await api.verifySignInCode(phone, code);
    localName = await api.c.store.read('name');
    notifyListeners();
    return user!;
  }

  /// Pull to refresh: the account as the server has it now.
  Future<void> reloadUser() async {
    try {
      user = (await api.getMe())['user'] as Json;
      notifyListeners();
    } on ApiException {
      // offline: keep what we have
    }
  }

  /// The server asks for a name before the first booking (user.name_required).
  bool get nameRequired =>
      user?['name_required'] == true || name.trim().isEmpty;

  /// Saves the name on the phone and on the server (PATCH /me).
  Future<void> saveName(String n) async {
    localName = n.trim();
    await api.c.store.write('name', localName);
    if (user != null) {
      try {
        final r = await api.updateMe({'name': localName});
        final u = (r['user'] ?? r['data']) as Json?;
        user = {...user!, ...?u, 'name': localName, 'name_required': false};
      } on ApiException {
        // offline: kept on the phone, sent again next time
      }
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    user = null;
    localName = null;
    notifyListeners();
    await api.c.store.write('name', null);
    if (await api.c.signedIn) {
      await api.signOut();
    } else {
      await api.c.clearTokens();
    }
  }
}
