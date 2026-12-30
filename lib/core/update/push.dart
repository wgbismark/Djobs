import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/update/update_service.dart';

/// Push notifications (Firebase Cloud Messaging).
///
/// - Update pushes: topic `app-update` (from the Firebase console or the backend);
///   tapping one opens the store.
/// - Job, payment and other pushes: sent by the backend to this phone's token
///   (registered with POST /me/devices). In the app they show as a banner; tapped,
///   they open the app and the screen refreshes. data.type says what it is
///   (job, payment, case, chat, …) and data.job_id which job.
class UpdatePush {
  static const topic = 'app-update';
  static bool _started = false, _asked = false;
  static StreamSubscription<String>? _refresh;

  /// A push arrived while the app is open (not an update push): show it.
  static void Function(RemoteMessage m)? onForeground;

  /// A push was tapped (not an update push): refresh what it is about.
  static void Function(Map<String, dynamic> data)? _onOpen;
  static Map<String, dynamic>? _pending;
  static set onOpen(void Function(Map<String, dynamic> data)? f) {
    _onOpen = f;
    final p = _pending;
    if (f != null && p != null) {
      _pending = null;
      f(p);
    }
  }

  static bool get ready => Firebase.apps.isNotEmpty;

  /// After Firebase is ready. Subscribing needs no permission; showing does (asked
  /// after sign-in, see [askAfterSignIn]).
  static Future<void> start() async {
    if (_started || !ready) return;
    _started = true;
    try {
      final m = FirebaseMessaging.instance;
      FirebaseMessaging.onMessageOpenedApp.listen(_opened);
      FirebaseMessaging.onMessage.listen((msg) {
        // In the foreground the in-app prompt already covers updates: no second prompt.
        if (isUpdate(
          msg.data,
          title: msg.notification?.title,
          body: msg.notification?.body,
        ))
          return;
        onForeground?.call(msg);
      });
      final first = await m.getInitialMessage();
      if (first != null) _opened(first);
      await m.subscribeToTopic(topic).timeout(const Duration(seconds: 20));
    } catch (_) {
      // No Google Play services, offline, …: the in-app prompt still works.
    }
  }

  /// Whether a push is about an update.
  static bool isUpdate(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    if (data['type'] == 'app_update' ||
        (data['store_url'] ?? '').toString().isNotEmpty)
      return true;
    if (data.isNotEmpty) return false;
    final t = '${title ?? ''} ${body ?? ''}'.toLowerCase();
    return t.contains('update') || t.contains('new version');
  }

  static void _opened(RemoteMessage m) {
    if (isUpdate(
      m.data,
      title: m.notification?.title,
      body: m.notification?.body,
    )) {
      unawaited(UpdateService.openStore('${m.data['store_url'] ?? ''}'));
      return;
    }
    final f = _onOpen;
    if (f == null) {
      _pending = m.data; // the app is still starting: delivered once it's ready
    } else {
      f(m.data);
    }
  }

  /// Asks to show notifications, once per launch, only after the person signed in
  /// (never on the very first screen).
  static Future<void> askAfterSignIn() async {
    if (_asked || !ready) return;
    _asked = true;
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {}
  }

  /// Tells the backend where to send this person's pushes (POST /me/devices), and
  /// again whenever Firebase changes the token. Quiet if the backend doesn't have
  /// the endpoint yet (404): it is tried again on the next launch.
  static Future<void> register(DjobsApi api) async {
    if (!ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 20),
      );
      if (token == null || token.isEmpty) return;
      await _send(api, token);
      _refresh ??= FirebaseMessaging.instance.onTokenRefresh.listen(
        (t) => _send(api, t),
      );
    } catch (_) {
      // Offline or no Play services: next launch.
    }
  }

  static Future<void> _send(DjobsApi api, String token) async {
    try {
      final version = (await PackageInfo.fromPlatform()).version;
      await api.registerDevice(
        token: token,
        platform: Platform.isIOS ? 'ios' : 'android',
        appVersion: version,
        deviceId: await api.c.deviceId(),
      );
    } on ApiException catch (_) {
      // 404 until the backend adds it; other errors: next launch.
    } catch (_) {}
  }

  /// Signed out: the backend forgets this phone, and the old token stops working,
  /// so the next person on this phone never gets the last one's pushes. The phone
  /// stays on the update topic.
  static Future<void> signedOut(DjobsApi api) async {
    if (!ready) return;
    try {
      await api
          .removeDevice(await api.c.deviceId())
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    try {
      await _refresh?.cancel();
      _refresh = null;
      await FirebaseMessaging.instance.deleteToken();
      await FirebaseMessaging.instance.subscribeToTopic(topic);
    } catch (_) {}
  }
}
