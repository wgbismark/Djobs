import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';

/// The D-JOBS Firebase project (djobs-fad2b): app config, not secrets.
/// Empty values = Firebase is skipped and the app works as before.
class DjobsFirebase {
  static const _projectId = 'djobs-fad2b';
  static const _senderId = '315505115168';
  static const _androidApiKey = 'AIzaSyCf7-T9cejkBtKpDd8i2sEoBMfdG-Gdjx0';
  static const _androidAppId = '1:315505115168:android:14c355d056e180f71e3c45';
  static const _iosApiKey = 'AIzaSyAgj1gm6t3D4qmCORFY9MJHZAZqC_Gmqeg';
  static const _iosAppId = '1:315505115168:ios:227e22953f4ca18c1e3c45';

  static FirebaseOptions? get current {
    final ios = Platform.isIOS;
    final key = ios ? _iosApiKey : _androidApiKey,
        app = ios ? _iosAppId : _androidAppId;
    if (key.isEmpty || app.isEmpty || _senderId.isEmpty) return null;
    return FirebaseOptions(
      apiKey: key,
      appId: app,
      messagingSenderId: _senderId,
      projectId: _projectId,
      storageBucket: '$_projectId.firebasestorage.app',
      iosBundleId: ios ? 'com.wgghana.djobs' : null,
    );
  }
}
