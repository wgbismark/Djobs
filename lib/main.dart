import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:djobs/app.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/widgets/splash.dart';
import 'package:djobs/providers.dart';
import 'package:djobs/firebase_options.dart';
import 'package:djobs/core/update/push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase is only for update notices: if it isn't set up or fails, the app starts anyway.
  try {
    final options = DjobsFirebase.current;
    if (options != null) {
      await Firebase.initializeApp(options: options)
          .timeout(const Duration(seconds: 8));
      unawaited(UpdatePush.start());
    }
  } catch (e) {
    debugPrint('Firebase not started: $e');
  }

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(MultiProvider(providers: djobsProviders(), child: const _Launch()));
}

/// The animated splash in front of the app; it lifts once the saved sign-in is checked.
class _Launch extends StatelessWidget {
  const _Launch();

  @override
  Widget build(BuildContext context) {
    final settled =
        context.select<AccountStore, bool>((a) => a.settled) &&
        context.select<RoleStore, bool>((r) => r.loaded);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery.fromView(
        view: View.of(context),
        child: SplashGate(ready: settled, child: const DjobsApp()),
      ),
    );
  }
}
