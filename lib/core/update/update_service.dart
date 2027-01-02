import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:djobs/core/update/update_decision.dart';

/// One new thing in a release, for "What's new" and the update prompt.
class Feature {
  const Feature(this.icon, this.title, this.body);
  final String icon, title, body;

  static List<Feature> fromJson(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final f in list)
          if (f is Map && '${f['title'] ?? ''}'.trim().isNotEmpty)
            Feature(
              '${f['icon'] ?? 'star'}',
              '${f['title']}'.trim(),
              '${f['body'] ?? ''}'.trim(),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// What's new in this release (shown once after updating).
const _latestNews = <Feature>[
  Feature(
    'bell',
    'Never miss an update',
    'D-JOBS now tells you when a new version is ready, so you always have the latest features.',
  ),
  Feature(
    'handshake',
    'Choose your partner manager',
    'Artisans can type a partner manager’s code, pick one nearby, or register without one, from anywhere in Ghana.',
  ),
  Feature(
    'support',
    'Ask for help',
    'Approved artisans can ask their partner manager a question and get the answer in the app and by SMS.',
  ),
  Feature(
    'photo',
    'See it before you send it',
    'Every photo you take opens full screen first, so you can retake a blurry one or remove a mistake.',
  ),
  Feature(
    'camera',
    'Photos of the finished work',
    'Artisans can add photos and a short video when they finish; customers see them before confirming.',
  ),
];

/// What's new in each version, shown once on the first launch after updating.
/// Add the next version here with each release.
const whatsNew = <String, List<Feature>>{
  '1.0.32': _latestNews,
  '1.0.33': _latestNews,
  '1.0.37': [
    Feature(
      'work',
      'A fresh new home',
      'A cleaner home screen for artisans, and your Profile is now right in the bottom bar.',
    ),
    Feature(
      'bolt',
      'Updates, automatically',
      'D-JOBS tells you as soon as a new version is in the store, and updates in a tap.',
    ),
    Feature(
      'shield',
      'A smarter face check',
      'The camera helps you take a clear photo the first time.',
    ),
    Feature(
      'bell',
      'Notifications in the app',
      'Every update about your jobs and money, in one place, with the D-JOBS logo.',
    ),
  ],
  '1.0.38': [
    Feature(
      'camera',
      'Your whole face in your picture',
      'Profile pictures now show your full head, on your card too. Tap one to see it whole.',
    ),
    Feature(
      'photo',
      'Smoother photo uploads',
      'After you add a photo during registration, the form stays where you are.',
    ),
  ],
  '1.0.39': [
    Feature(
      'shield',
      'Your picture is locked',
      'Artisan profile pictures come from the face check and can no longer be changed, so customers know it is really you.',
    ),
  ],
  '1.0.40': [
    Feature(
      'camera',
      'No selfie to take',
      'Artisan sign up is shorter: the face check photo is used, so there is no separate selfie step.',
    ),
  ],
};

/// The Remote Config values (edited by the owner in the Firebase console).
class UpdateConfig {
  const UpdateConfig({
    this.latest = '0.0.0',
    this.min = '0.0.0',
    this.title = '',
    this.message = '',
    this.storeUrl = '',
    this.features = const [],
  });
  final String latest, min, title, message, storeUrl;
  final List<Feature> features;
}

/// What to show now: nothing, the update prompt (soft or forced), or "What's new".
enum PlanKind { soft, forced, whatsNew }

/// What the store itself says (Google Play on Android, the App Store on iPhone).
class StoreInfo {
  const StoreInfo({
    required this.available,
    this.version = '',
    this.key = '',
    this.url = '',
    this.playFlow = false,
  });

  /// A newer version is live in the store.
  final bool available;

  /// Its version name when the store gives it (the App Store does; Play gives only a code).
  final String version;

  /// Identifies that version for "Later" (once a day per version).
  final String key;

  /// Where Update goes (empty: the usual store link).
  final String url;

  /// Google Play can update in the app (download and restart) with its own screen.
  final bool playFlow;
}

class UpdatePlan {
  const UpdatePlan(
    this.kind, {
    required this.installed,
    this.config = const UpdateConfig(),
    this.features = const [],
    this.laterKey,
    this.playFlow = false,
  });
  final PlanKind kind;
  final String installed;
  final UpdateConfig config;
  final List<Feature> features;

  /// What "Later" remembers (the version, or the store's code); null = config.latest.
  final String? laterKey;

  /// Update opens Google Play's in-app update screen.
  final bool playFlow;
}

/// Small key–value store (secure storage in the app, a map in tests).
class UpdatePrefs {
  UpdatePrefs({
    Future<String?> Function(String k)? read,
    Future<void> Function(String k, String v)? write,
  }) : _read = read ?? ((k) => const FlutterSecureStorage().read(key: k)),
       _write =
           write ??
           ((k, v) => const FlutterSecureStorage().write(key: k, value: v));
  final Future<String?> Function(String k) _read;
  final Future<void> Function(String k, String v) _write;

  Future<String?> read(String k) async {
    try {
      return await _read(k);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String k, String v) async {
    try {
      await _write(k, v);
    } catch (_) {}
  }

  static UpdatePrefs memory([Map<String, String>? m]) {
    final map = m ?? <String, String>{};
    return UpdatePrefs(
      read: (k) async => map[k],
      write: (k, v) async => map[k] = v,
    );
  }
}

const _android =
    'https://play.google.com/store/apps/details?id=com.wgghana.djobs';
const _ios = 'https://apps.apple.com/app/id6849558369';

/// "A new version is available" (Firebase Remote Config) and "What's new".
class UpdateService {
  UpdateService({
    Future<UpdateConfig?> Function()? load,
    Future<String?> Function()? installed,
    UpdatePrefs? prefs,
    DateTime Function()? now,
    Future<StoreInfo?> Function(String installed)? store,
    this.ios = false,
  }) : _load = load ?? _remote,
       _installed = installed ?? _appVersion,
       _prefs = prefs ?? UpdatePrefs(),
       _now = now ?? DateTime.now,
       _store = store ?? storeCheck;

  final Future<StoreInfo?> Function(String installed) _store;
  final Future<UpdateConfig?> Function() _load;
  final Future<String?> Function() _installed;
  final UpdatePrefs _prefs;
  final DateTime Function() _now;
  final bool ios;

  static const _laterVersion = 'update_later_version',
      _laterDay = 'update_later_day',
      _seen = 'whats_new_seen';

  static Future<String?> _appVersion() async {
    try {
      return (await PackageInfo.fromPlatform())
          .version; // major.minor.patch only
    } catch (_) {
      return null;
    }
  }

  /// Reads Remote Config. Null when Firebase isn't set up or can't be reached.
  static Future<UpdateConfig?> _remote() async {
    if (Firebase.apps.isEmpty) return null;
    final p = !kIsWeb && Platform.isIOS ? 'ios' : 'android';
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 12),
          minimumFetchInterval: kDebugMode
              ? Duration.zero
              : const Duration(hours: 1),
        ),
      );
      await rc.setDefaults({
        '${p}_latest_version': '0.0.0',
        '${p}_min_supported_version': '0.0.0',
        'update_title': '',
        'update_message': '',
        '${p}_store_url': p == 'ios' ? _ios : _android,
        'update_features': '[]',
      });
      await rc.fetchAndActivate().timeout(const Duration(seconds: 15));
      return UpdateConfig(
        latest: rc.getString('${p}_latest_version'),
        min: rc.getString('${p}_min_supported_version'),
        title: rc.getString('update_title'),
        message: rc.getString('update_message'),
        storeUrl: rc.getString('${p}_store_url'),
        features: Feature.fromJson(rc.getString('update_features')),
      );
    } catch (_) {
      // Offline, or not activated yet: whatever was fetched before still counts.
      try {
        final rc = FirebaseRemoteConfig.instance;
        return UpdateConfig(
          latest: rc.getString('${p}_latest_version'),
          min: rc.getString('${p}_min_supported_version'),
          title: rc.getString('update_title'),
          message: rc.getString('update_message'),
          storeUrl: rc.getString('${p}_store_url'),
          features: Feature.fromJson(rc.getString('update_features')),
        );
      } catch (_) {
        return null;
      }
    }
  }

  String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';

  /// What to show now. [usedBefore]: the app was used before this version
  /// (so "What's new" makes sense even on the first launch with this feature).
  Future<UpdatePlan?> check({required bool usedBefore}) async {
    final installed = await _installed();
    if (installed == null) return null;
    final config = await _load() ?? const UpdateConfig();
    switch (decideUpdate(
      installed: installed,
      latest: config.latest,
      min: config.min,
    )) {
      case UpdateDecision.forced:
        return UpdatePlan(
          PlanKind.forced,
          installed: installed,
          config: config,
          features: config.features,
        );
      case UpdateDecision.soft:
        final later = await _prefs.read(_laterVersion),
            day = await _prefs.read(_laterDay);
        if (later != config.latest || day != _day(_now())) {
          return UpdatePlan(
            PlanKind.soft,
            installed: installed,
            config: config,
            features: config.features,
          );
        }
      case UpdateDecision.none:
        // Automatic: ask the store itself whether a newer version is live.
        final s = await _store(installed);
        if (s != null && s.available) {
          final later = await _prefs.read(_laterVersion),
              day = await _prefs.read(_laterDay);
          if (later != s.key || day != _day(_now())) {
            return UpdatePlan(
              PlanKind.soft,
              installed: installed,
              // Firebase's words may describe an older update: the plain message here.
              config: UpdateConfig(
                latest: s.version,
                storeUrl: s.url.isNotEmpty ? s.url : config.storeUrl,
              ),
              laterKey: s.key,
              playFlow: s.playFlow,
            );
          }
        }
    }
    // Just updated: show what's new in this version, once.
    final seen = await _prefs.read(_seen);
    final news =
        whatsNew[parseVersion(installed)?.join('.') ?? installed] ?? const [];
    if (seen == installed) return null;
    if (news.isEmpty || (seen == null && !usedBefore)) {
      await _prefs.write(
        _seen,
        installed,
      ); // a new install: nothing to tell yet
      return null;
    }
    return UpdatePlan(PlanKind.whatsNew, installed: installed, features: news);
  }

  /// "Later": not again today for this version.
  Future<void> later(UpdatePlan p) async {
    await _prefs.write(_laterVersion, p.laterKey ?? p.config.latest);

    await _prefs.write(_laterDay, _day(_now()));
  }

  /// "What's new" was seen for this version.
  Future<void> seen(UpdatePlan p) => _prefs.write(_seen, p.installed);

  /// Opens D-JOBS in the store. False when no store app or browser could open it.
  static Future<bool> openStore([String? url]) async {
    final ios = !kIsWeb && Platform.isIOS;
    final fallback = ios ? _ios : _android;
    final target = (url ?? '').trim().isEmpty ? fallback : url!.trim();
    try {
      if (!ios) {
        // The Play Store app first, then the web page.
        final id =
            Uri.tryParse(target)?.queryParameters['id'] ?? 'com.wgghana.djobs';
        if (await launchUrl(
          Uri.parse('market://details?id=$id'),
          mode: LaunchMode.externalApplication,
        ))
          return true;
      }
      return await launchUrl(
        Uri.parse(target),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      try {
        return await launchUrl(
          Uri.parse(fallback),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        return false;
      }
    }
  }
}

/// Asks the store whether a newer D-JOBS is live: Google Play's in-app update check
/// on Android (only after Google has approved it), the App Store's lookup on iPhone.
/// Null when it can't tell (offline, or not installed from the store): the app then
/// relies on the Firebase setting.
Future<StoreInfo?> storeCheck(String installed) async {
  if (kIsWeb) return null;
  try {
    if (Platform.isAndroid) {
      final i = await InAppUpdate.checkForUpdate().timeout(
        const Duration(seconds: 12),
      );
      final available =
          i.updateAvailability == UpdateAvailability.updateAvailable ||
          i.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress;
      return StoreInfo(
        available: available,
        key: 'play:${i.availableVersionCode ?? ''}',
        playFlow: available && i.immediateUpdateAllowed,
      );
    }
    if (Platform.isIOS) {
      for (final country in const ['gh', '']) {
        final q = country.isEmpty ? '' : '&country=$country';
        final r = await http
            .get(
              Uri.parse(
                'https://itunes.apple.com/lookup?bundleId=com.wgghana.djobs$q',
              ),
            )
            .timeout(const Duration(seconds: 12));
        if (r.statusCode != 200) continue;
        final j = jsonDecode(r.body);
        final results = j is Map && j['results'] is List
            ? j['results'] as List
            : const [];
        if (results.isEmpty || results.first is! Map) continue;
        final app = results.first as Map;
        final v = '${app['version'] ?? ''}';
        if (parseVersion(v) == null) continue;
        return StoreInfo(
          available: (compareVersions(installed, v) ?? 0) < 0,
          version: v,
          key: v,
          url: '${app['trackViewUrl'] ?? ''}',
        );
      }
    }
  } catch (_) {}
  return null;
}

/// Update: Google Play's own screen (downloads, then restarts D-JOBS) when it can,
/// otherwise the store page. False when nothing could be opened.
Future<bool> startUpdate(UpdatePlan p) async {
  if (p.playFlow && !kIsWeb && Platform.isAndroid) {
    try {
      final r = await InAppUpdate.performImmediateUpdate();
      if (r == AppUpdateResult.success) return true;
      if (r == AppUpdateResult.userDeniedUpdate)
        return true; // they chose not to: no error
    } catch (_) {}
  }
  return UpdateService.openStore(p.config.storeUrl);
}
