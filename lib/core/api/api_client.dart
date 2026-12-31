import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

/// Override with --dart-define=API_URL=...
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://api.domesticjobs.org/v1',
);

/// Payments can go to another server while testing (e.g. staging, which approves every
/// payment): --dart-define=PAY_API_URL=https://api-staging.domesticjobs.org/v1
const payApiUrl = String.fromEnvironment('PAY_API_URL', defaultValue: apiUrl);

const _prodUrl = 'https://api.domesticjobs.org/v1';

/// An error from the API (RFC 9457 problem JSON), or no connection (status 0).
class ApiException implements Exception {
  final int status;
  final String? code;
  final String? purpose;
  final String message;

  /// Field name to its messages, when [code] is VALIDATION_FAILED.
  final Map<String, List<String>> fields;
  const ApiException(
    this.status,
    this.message, {
    this.code,
    this.purpose,
    this.fields = const {},
  });

  bool get offline => status == 0;
  bool get signedOut => status == 401;
  String get detailForUi => message;

  factory ApiException.from(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Json;
      final errors = j['errors'];
      return ApiException(
        r.statusCode,
        '${j['detail'] ?? j['title'] ?? 'Something went wrong. (Error ${r.statusCode})'}',
        code: j['code']?.toString(),
        purpose: j['purpose']?.toString(),
        fields: errors is Map
            ? {
                for (final e in errors.entries)
                  '${e.key}': e.value is List
                      ? [for (final m in e.value as List) '$m']
                      : ['${e.value}'],
              }
            : const {},
      );
    } catch (_) {
      return ApiException(
        r.statusCode,
        // Not an answer the app can read (a server or network page): the number says which.
        'Something went wrong. Please try again. (Error ${r.statusCode})',
      );
    }
  }

  @override
  String toString() => message;
}

/// Where the sign-in is kept between launches.
abstract class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class MemoryTokenStore implements TokenStore {
  final _m = <String, String>{};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _m.remove(key) : _m[key] = value;
}

/// A file to upload.
class ApiFile {
  final String field, name;
  final List<int> bytes;
  const ApiFile(this.field, this.name, this.bytes);
}

/// Talks to the D-JOBS API: sign-in, token refresh, errors and idempotency.
class ApiClient {
  ApiClient(
    this.store, {
    http.Client? client,
    this.base = apiUrl,
    String? tokensFor,
    this.owner,
  }) : _http = client ?? http.Client(),
       _scope = (tokensFor ?? base) == _prodUrl
           ? ''
           : '${Uri.parse(tokensFor ?? base).host}:';
  final TokenStore store;
  final String base;

  /// Each server keeps its own sign-in, so a staging build never wipes the production one.
  final String _scope;
  String _k(String key) => '$_scope$key';

  /// When set, this client borrows [owner]'s sign-in: only the owner refreshes or ends it.
  final ApiClient? owner;
  final http.Client _http;
  Future<bool>? _refreshing;

  /// Called when the sign-in has ended and the person must sign in again.
  void Function()? onSignedOut;

  Future<bool> get signedIn async => await store.read(_k('refresh')) != null;

  /// One key per thing the person does. Reuse it when retrying the same action,
  /// so a payment can never be taken twice.
  static String newKey() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// A stable ID for this phone.
  Future<String> deviceId() async {
    var id = await store.read('device');
    if (id == null) await store.write('device', id = newKey());
    return id;
  }

  Future<void> saveTokens(Json t) async {
    await store.write(_k('access'), t['access_token'] as String);
    final refresh = t['refresh_token'];
    if (refresh is String && refresh.isNotEmpty)
      await store.write(_k('refresh'), refresh);
  }

  Future<void> clearTokens() async {
    await store.write(_k('access'), null);
    await store.write(_k('refresh'), null);
  }

  Future<Json> get(
    String path, {
    Map<String, Object?> query = const {},
    bool auth = true,
  }) => _send('GET', path, query: query, auth: auth);

  Future<Json> post(
    String path, {
    Json? body,
    Map<String, String>? form,
    List<ApiFile> files = const [],
    String? key,
    bool auth = true,
  }) => _send(
    'POST',
    path,
    body: body,
    form: form,
    files: files,
    key: key,
    auth: auth,
  );

  Future<Json> put(
    String path, {
    Json? body,
    Map<String, String>? form,
    List<ApiFile> files = const [],
    String? key,
    bool auth = true,
  }) => _send(
    'PUT',
    path,
    body: body,
    form: form,
    files: files,
    key: key,
    auth: auth,
  );

  Future<Json> patch(
    String path, {
    Json? body,
    Map<String, String>? form,
    List<ApiFile> files = const [],
    String? key,
    bool auth = true,
  }) => _send(
    'PATCH',
    path,
    body: body,
    form: form,
    files: files,
    key: key,
    auth: auth,
  );

  Future<Json> delete(
    String path, {
    Json? body,
    String? key,
    bool auth = true,
  }) => _send('DELETE', path, body: body, key: key, auth: auth);

  Future<Json> _send(
    String method,
    String path, {
    Map<String, Object?> query = const {},
    Json? body,
    Map<String, String>? form,
    List<ApiFile> files = const [],
    String? key,
    bool auth = true,
  }) async {
    Future<http.Response> once(String? token) async {
      final q = {
        for (final e in query.entries)
          if (e.value != null) e.key: '${e.value}',
      };
      final uri = Uri.parse('$base$path')
          .replace(queryParameters: q.isEmpty ? null : q);
      final http.BaseRequest req;
      if (form != null || files.isNotEmpty) {
        req = http.MultipartRequest(method, uri)
          ..fields.addAll(form ?? const {})
          ..files.addAll([
            for (final f in files)
              http.MultipartFile.fromBytes(f.field, f.bytes, filename: f.name),
          ]);
      } else {
        final r = http.Request(method, uri);
        if (body != null) {
          r.headers['Content-Type'] = 'application/json';
          r.body = jsonEncode(body);
        }
        req = r;
      }
      req.headers['Accept'] = 'application/json';
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      if (key != null) req.headers['Idempotency-Key'] = key;
      try {
        return await http.Response.fromStream(
          await _http
              .send(req)
              .timeout(Duration(seconds: files.isEmpty ? 25 : 120)),
        );
      } on TimeoutException {
        throw const ApiException(
          0,
          'That took too long. Check your internet and try again.',
        );
      } on http.ClientException {
        throw const ApiException(
          0,
          'You seem to be offline. Check your internet and try again.',
        );
      }
    }

    final token = auth ? await store.read(_k('access')) : null;
    var r = await once(token);
    if (r.statusCode == 401 && auth && await (owner ?? this)._refresh(token))
      r = await once(await store.read(_k('access')));
    if (r.statusCode >= 400) throw ApiException.from(r);
    if (r.bodyBytes.isEmpty) return {};
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    return j is Json ? j : {'data': j};
  }

  /// Refresh tokens work once and reusing one ends the sign-in, so calls that
  /// fail together share a single refresh.
  Future<bool> _refresh(String? failed) async {
    final now = await store.read(_k('access'));
    if (now != null && now != failed)
      return true; // another call already did it
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final refresh = await store.read(_k('refresh'));
    if (refresh == null) return false;
    try {
      await saveTokens(
        await _send(
          'POST',
          '/auth/refresh',
          body: {'refresh_token': refresh, 'device_id': await deviceId()},
          auth: false,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (!e.signedOut) rethrow; // offline or server trouble: stay signed in
      await clearTokens();
      onSignedOut?.call();
      return false;
    }
  }
}
