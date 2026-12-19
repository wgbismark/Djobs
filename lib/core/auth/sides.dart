import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/phone_sign_in.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/shop/state/shop_store.dart';

/// After the server signs someone in, each side asks it where they are.

Future<void> enterCustomer(BuildContext context, Json user, String name) async {
  context.read<AuthStore>().adopt(user, name);
  // Pick up an open booking made earlier (on this or another phone).
  await context.read<JobStore>().restoreFromServer();
}

Future<void> enterArtisan(BuildContext context, Json user, String name) async {
  final session = context.read<SessionStore>(), work = context.read<WorkStore>();
  Json? profile;
  try {
    profile = (await context.read<DjobsApi>().getMyArtisanProfile())['artisan'] as Json;
  } on ApiException catch (e) {
    if (e.status != 404) rethrow; // 404: not registered as an artisan yet
  }
  session.adopt(user, name, profile);
  work.clearDemo(); // signed in: no sample job posts
  // A verified artisan goes online on the server and sees real requests nearby.
  if (profile?['status'] == 'active') work.setOnline(true);
}

/// Pull to refresh on the artisan side: account, artisan profile (status, approval,
/// trades, rating, photo) and the latest requests.
Future<void> refreshArtisan(BuildContext context) async {
  final account = context.read<AccountStore>(), session = context.read<SessionStore>(), work = context.read<WorkStore>();
  final api = context.read<DjobsApi>();
  await account.reloadUser();
  final u = account.user;
  if (u == null) return;
  try {
    final p = (await api.getMyArtisanProfile())['artisan'] as Json?;
    if (p == null) return; // not registered yet: keep what they are filling in
    session.adopt(u, account.name, p);
    work.clearDemo();
    if (p['status'] == 'active' && !work.online) work.setOnline(true);
  } on ApiException {
    return;
  }
  await work.refresh();
}

/// Pull to refresh on the customer side: account and bookings.
Future<void> refreshCustomer(BuildContext context) async {
  final account = context.read<AccountStore>(), jobs = context.read<JobStore>();
  await account.reloadUser();
  await jobs.restoreFromServer();
}

Future<void> enterShop(BuildContext context, Json user, String name) async {
  final shop = context.read<ShopStore>();
  final api = context.read<DjobsApi>();
  final mine = (await api.getMyShop())['data'] as Json?;
  List<dynamic> products = const [];
  if (mine?['status'] == 'active') products = ((await api.listMyProducts())['data'] as List?) ?? const [];
  shop.adopt(user, mine, products);
}

/// Google Play builds (--dart-define=STORE=true): real accounts only, no demo mode.
const storeBuild = bool.fromEnvironment('STORE');

/// Opens phone sign-in for one side.
void openSignIn(BuildContext context, {required String lead, required Future<void> Function(BuildContext, Json, String) enter, Future<void> Function()? demo, String? demoLabel}) {
  djPush(
    context,
    PhoneSignInScreen(lead: lead, onSignedIn: (u, n) => enter(context, u, n), onDemo: storeBuild ? null : demo, demoLabel: demoLabel),
  );
}

/// When the app opens with a saved sign-in, go straight in.
class AutoEnter extends StatefulWidget {
  const AutoEnter({super.key, required this.enter, required this.child});
  final Future<void> Function(BuildContext, Json, String) enter;
  final Widget child;
  @override
  State<AutoEnter> createState() => _AutoEnterState();
}

class _AutoEnterState extends State<AutoEnter> {
  late final AccountStore _account = context.read<AccountStore>();
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    _account.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    final u = _account.user;
    if (_tried || u == null || !mounted) return;
    _tried = true;
    widget.enter(context, u, _account.name).catchError((Object _) {});
  }

  @override
  void dispose() {
    _account.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
