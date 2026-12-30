import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/update/update_service.dart';

/// What push needs from the phone and Firebase Messaging (a fake in tests).
class PushPlatform {
  const PushPlatform();
  bool get isIOS => !kIsWeb && Platform.isIOS;
  Future<String?> apnsToken() => FirebaseMessaging.instance.getAPNSToken();
  Future<String?> token() => FirebaseMessaging.instance.getToken();
  Future<void> subscribe(String topic) =>
      FirebaseMessaging.instance.subscribeToTopic(topic);
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();

  /// True when the person allowed notifications (or provisionally, on iPhone).
  Future<bool> requestPermission() async {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  Future<String> appVersion() async =>
      (await PackageInfo.fromPlatform()).version;
}

/// Push notifications (Firebase Cloud Messaging).
///
/// - Update pushes: topic `app-update` (from the Firebase console or the backend);
///   tapping one opens the store.
/// - Job, payment and other pushes: sent by the backend to this phone's token
///   (registered with POST /me/devices). In the app they show as a banner; tapped,
///   they open the app and the screen refreshes. data.type says what it is
///   (job, payment, case, chat, …) and data.job_id which job.
///
/// On iPhone, Firebase can only give a token (or join a topic) once Apple has given
/// the APNs token, which can take a few seconds and comes only after notifications
/// are allowed. So on iOS every step waits for it, and whatever couldn't be done is
/// tried again when permission is granted or the token changes. Android is unchanged.
class UpdatePush {
  static const topic = 'app-update';

  /// Swappable in tests.
  @visibleForTesting
  static PushPlatform platform = const PushPlatform();
  @visibleForTesting
  static bool Function() isReady = () => Firebase.apps.isNotEmpty;

  /// How long to wait for Apple's APNs token: [apnsTries] × [apnsStep] (10 s).
  @visibleForTesting
  static Duration apnsStep = const Duration(milliseconds: 500);
  @visibleForTesting
  static int apnsTries = 20;

  static bool _started = false, _asked = false, _topicPending = false;
  static StreamSubscription<String>? _sendOnRefresh, _topicOnRefresh;

  /// Joining the update topic failed (no APNs token yet, offline, …) and will be retried.
  static bool get topicPending => _topicPending;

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

  static bool get ready => isReady();

  /// After Firebase is ready. Joining the topic needs no permission on Android; on
  /// iPhone it waits for Apple's token and is retried after permission is granted.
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
    } catch (_) {
      // No Google Play services, …: the in-app prompt still works.
    }
    await subscribeTopic();
  }

  /// Waits (iPhone only) until Apple has given the APNs token. False if it didn't
  /// come in time; Android is always ready.
  @visibleForTesting
  static Future<bool> apnsReady() async {
    if (!platform.isIOS) return true;
    for (var i = 0; i < apnsTries; i++) {
      try {
        if ((await platform.apnsToken()) != null) return true;
      } catch (_) {}
      if (i < apnsTries - 1) await Future<void>.delayed(apnsStep);
    }
    return false;
  }

  /// Joins the update topic; if it can't yet, remembers to try again (after
  /// permission is granted, or when Firebase gives a new token).
  @visibleForTesting
  static Future<bool> subscribeTopic() async {
    if (!ready) return false;
    if (await apnsReady()) {
      try {
        await platform.subscribe(topic).timeout(const Duration(seconds: 20));
        _topicPending = false;
        return true;
      } catch (_) {}
    }
    _topicPending = true;
    _topicOnRefresh ??= _listenRefresh((_) {
      if (_topicPending) unawaited(subscribeTopic());
    });
    return false;
  }

  static StreamSubscription<String>? _listenRefresh(void Function(String t) f) {
    try {
      return platform.tokenRefresh.listen(f, onError: (Object _) {});
    } catch (_) {
      return null;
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
  /// (never on the very first screen). Once allowed, a topic join that failed is
  /// tried again (on iPhone, Apple's token usually arrives right after this).
  static Future<void> askAfterSignIn() async {
    if (_asked || !ready) return;
    _asked = true;
    var allowed = false;
    try {
      allowed = await platform.requestPermission();
    } catch (_) {}
    if (allowed && _topicPending) await subscribeTopic();
  }

  /// Tells the backend where to send this person's pushes (POST /me/devices), and
  /// again whenever Firebase changes the token, even if the first try fails (on
  /// iPhone the token often comes a little later). Quiet if the backend doesn't
  /// have the endpoint yet (404): it is tried again on the next launch.
  static Future<void> register(DjobsApi api) async {
    if (!ready) return;
    _sendOnRefresh ??= _listenRefresh((t) => unawaited(_send(api, t)));
    if (!await apnsReady())
      return; // the refresh listener sends it when it comes
    try {
      final token = await platform.token().timeout(const Duration(seconds: 20));
      if (token != null && token.isNotEmpty) await _send(api, token);
    } catch (_) {
      // apns-token-not-set, offline, no Play services: the listener catches the next token.
    }
  }

  static Future<void> _send(DjobsApi api, String token) async {
    try {
      await api.registerDevice(
        token: token,
        platform: platform.isIOS ? 'ios' : 'android',
        appVersion: await platform.appVersion(),
        deviceId: await api.c.deviceId(),
      );
    } on ApiException catch (_) {
      // 404 until the backend adds it; other errors: next launch.
    } catch (_) {}
  }

  /// Signed out: the backend forgets this phone, and the old token stops working,
  /// so the next person on this phone never gets the last one's pushes. The phone
  /// stays on the update topic (waiting for Apple's token on iPhone, retried later
  /// if it can't yet).
  static Future<void> signedOut(DjobsApi api) async {
    if (!ready) return;
    try {
      await api
          .removeDevice(await api.c.deviceId())
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    try {
      await _sendOnRefresh?.cancel();
    } catch (_) {}
    _sendOnRefresh = null;
    try {
      await platform.deleteToken();
    } catch (_) {}
    await subscribeTopic();
  }

  /// Back to a fresh start (tests only).
  @visibleForTesting
  static Future<void> reset() async {
    await _sendOnRefresh?.cancel();
    await _topicOnRefresh?.cancel();
    _sendOnRefresh = _topicOnRefresh = null;
    _started = _asked = _topicPending = false;
    _pending = null;
    platform = const PushPlatform();
    isReady = () => Firebase.apps.isNotEmpty;
    apnsStep = const Duration(milliseconds: 500);
    apnsTries = 20;
  }
}
