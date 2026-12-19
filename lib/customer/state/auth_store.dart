import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:djobs/core/data/models.dart';

/// Auth contract. Today it is backed by [MockAuthService]; swap in a
/// Firebase/backend implementation without touching the screens.
abstract class AuthService {
  Future<Customer> signInWithEmail(String email, String password);
  Future<Customer> signUpWithEmail({required String name, required String email, required String phone, required String password});
  Future<Customer?> signInWithGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class MockAuthService implements AuthService {
  final _accounts = <String, ({String password, Customer customer})>{
    'ama@djobs.gh': (password: 'password', customer: Customer(name: 'Ama Asante', email: 'ama@djobs.gh', phone: '024 412 7788')),
    'kofi@djobs.gh': (password: 'kofi1234', customer: Customer(name: 'Kofi Adjei', email: 'kofi@djobs.gh', phone: '020 555 1234')),
    'efua@djobs.gh': (password: 'efua1234', customer: Customer(name: 'Efua Mensah', email: 'efua@djobs.gh', phone: '027 888 4321')),
    'test@djobs.gh': (password: 'test1234', customer: Customer(name: 'Test Customer', email: 'test@djobs.gh', phone: '055 000 0000')),
  };

  Future<void> _latency() => Future.delayed(const Duration(milliseconds: 900));

  @override
  Future<Customer> signInWithEmail(String email, String password) async {
    await _latency();
    final acc = _accounts[email.trim().toLowerCase()];
    if (acc == null) throw AuthException('No account found for this email. Create one instead?');
    if (acc.password != password) throw AuthException('That password isn’t right. Try again or reset it.');
    return acc.customer;
  }

  @override
  Future<Customer> signUpWithEmail({required String name, required String email, required String phone, required String password}) async {
    await _latency();
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) throw AuthException('An account with this email already exists. Sign in instead.');
    final c = Customer(name: name.trim(), email: key, phone: phone.trim());
    _accounts[key] = (password: password, customer: c);
    return c;
  }

  @override
  Future<Customer?> signInWithGoogle() async {
    await Future.delayed(const Duration(milliseconds: 1200));
    return Customer(name: 'Ama Asante', email: 'ama.asante@gmail.com', phone: '');
  }

  @override
  Future<void> sendPasswordReset(String email) => _latency();

  @override
  Future<void> signOut() async {}
}

class AuthStore extends ChangeNotifier {
  AuthStore(this._service);
  final AuthService _service;

  Customer? user;
  Address? address;
  bool busy = false;

  bool get signedIn => user != null;
  /// Reading the saved address after sign-in; don't ask for one meanwhile.
  bool loadingAddress = false;
  bool get needsAddress => signedIn && address == null && !loadingAddress;

  Future<T> _run<T>(Future<T> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) => _run(() async {
    user = await _service.signInWithEmail(email, password);
    // Returning demo user already has a saved address.
    address ??= const Address(label: 'Home', line: 'House 14, Lagos Avenue', area: 'East Legon, Accra', gps: 'GA-492-7731');
  });

  Future<void> signUp({required String name, required String email, required String phone, required String password}) =>
      _run(() async => user = await _service.signUpWithEmail(name: name, email: email, phone: phone, password: password));

  Future<bool> google() => _run(() async {
    final u = await _service.signInWithGoogle();
    if (u == null) return false;
    user = u;
    return true;
  });

  Future<void> resetPassword(String email) => _run(() => _service.sendPasswordReset(email));

  /// Called on sign-out, to end the server sign-in too.
  VoidCallback? onSignOut;

  /// Signed in by the D-JOBS server (phone + SMS code).
  void rename(String name) {
    user?.name = name;
    notifyListeners();
  }

  void adopt(Map<String, dynamic> u, String name) {
    user = Customer(name: name.isEmpty ? 'D-JOBS customer' : name, email: (u['email'] as String?) ?? '', phone: (u['phone'] as String?) ?? '');
    loadingAddress = true;
    _loadAddress('${u['id']}');
    notifyListeners();
  }

  /// The service address is kept on this phone per account (the API has no saved addresses yet).
  String? _owner;
  static const _store = FlutterSecureStorage();

  Future<void> _loadAddress(String owner) async {
    _owner = owner;
    try {
      final raw = await _store.read(key: 'djobs_address_$owner');
      if (raw == null || address != null) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      address = Address(
        label: '${m['label']}',
        line: '${m['line']}',
        area: '${m['area']}',
        gps: '${m['gps'] ?? ''}',
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
      );
      notifyListeners();
    } catch (_) {
      // no storage (tests)
    } finally {
      loadingAddress = false;
      notifyListeners();
    }
  }

  void saveAddress(Address a) {
    address = a;
    notifyListeners();
    final o = _owner;
    if (o != null) {
      _store
          .write(key: 'djobs_address_$o', value: jsonEncode({'label': a.label, 'line': a.line, 'area': a.area, 'gps': a.gps, 'lat': a.lat, 'lng': a.lng}))
          .catchError((_) {});
    }
  }

  void updatePhone(String phone) {
    user?.phone = phone;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _service.signOut();
    onSignOut?.call();
    user = null;
    address = null;
    notifyListeners();
  }
}
