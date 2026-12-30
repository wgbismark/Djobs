import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:djobs/core/update/update_service.dart';

/// Push for "D-JOBS has an update" (Firebase Cloud Messaging). Sent from the Firebase
/// console (Messaging → topic `app-update`, optional data type=app_update and
/// store_url) or later by the backend. Tapping it opens the store.
class UpdatePush {
  static const topic = 'app-update';
  static bool _started = false, _asked = false;

  /// After Firebase is ready. Subscribing needs no permission; showing does (asked
  /// after sign-in, see [askAfterSignIn]).
  static Future<void> start() async {
    if (_started || Firebase.apps.isEmpty) return;
    _started = true;
    try {
      final m = FirebaseMessaging.instance;
      FirebaseMessaging.onMessageOpenedApp.listen(_opened);
      final first = await m.getInitialMessage();
      if (first != null) _opened(first);
      await m.subscribeToTopic(topic).timeout(const Duration(seconds: 20));
      // In the foreground the in-app prompt already covers updates: no second prompt.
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
    if (!isUpdate(
      m.data,
      title: m.notification?.title,
      body: m.notification?.body,
    ))
      return;
    unawaited(UpdateService.openStore('${m.data['store_url'] ?? ''}'));
  }

  /// Asks to show notifications, once per launch, only after the person signed in
  /// (never on the very first screen).
  static Future<void> askAfterSignIn() async {
    if (_asked || Firebase.apps.isEmpty) return;
    _asked = true;
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {}
  }
}
