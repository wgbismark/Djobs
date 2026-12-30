import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/maps/maps.dart' show artisanSpot, currentSpot;
import 'package:djobs/core/notifications/notifications.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/shop/state/shop_store.dart';

/// Every store in the app, used by main() and the tests.
List<SingleChildWidget> djobsProviders() => [
  // Shared
  Provider(
    create: (_) {
      final store = SecureTokenStore();
      final main = ApiClient(store);
      // Payments may go to a test server, signed in with the main sign-in.
      return DjobsApi(main, pay: payApiUrl == apiUrl ? null : ApiClient(store, base: payApiUrl, tokensFor: apiUrl, owner: main));
    },
  ),
  ChangeNotifierProvider(create: (c) => AccountStore(c.read<DjobsApi>())..restore()),
  // Live updates follow the signed-in account: on at sign-in, off at sign-out.
  ChangeNotifierProvider(
    create: (c) {
      final account = c.read<AccountStore>(), live = Realtime(c.read<DjobsApi>());
      void follow() {
        final id = account.user?['id'];
        id == null ? live.stop() : live.start('$id');
      }
      account.addListener(follow);
      follow();
      return live;
    },
  ),
  ChangeNotifierProvider(create: (c) => RoleStore()..follow(c.read<AccountStore>())),
  ChangeNotifierProvider(create: (_) => ThemeStore()),
  ChangeNotifierProvider(create: (_) => CaseStore()),
  // The number on the bell (GET /me/notifications/unread), per side.
  ChangeNotifierProvider(create: (c) => NotificationsStore(c.read<DjobsApi>())),

  // Customer
  ChangeNotifierProvider(create: (c) => AuthStore(MockAuthService())..onSignOut = c.read<AccountStore>().signOut),
  ChangeNotifierProvider(create: (c) => JobStore(api: c.read<DjobsApi>())..listen(c.read<Realtime>().events)),
  // Shop
  ChangeNotifierProvider(create: (c) => ShopStore()..onSignOut = c.read<AccountStore>().signOut),
  // Artisan. Materials bought from the demo shop show up on the shop's side.
  ChangeNotifierProvider(create: (c) => SessionStore()..onSignOut = c.read<AccountStore>().signOut),
  ChangeNotifierProvider(
    create: (c) {
      final work = WorkStore(api: c.read<DjobsApi>())
        ..listen(c.read<Realtime>().events)..locate = currentSpot
        ..locateOnline = artisanSpot, shop = c.read<ShopStore>();
      return work..addListener(() {
        shop.syncArtisan(
          work.job?.materials,
          (m) => [
            for (final i in m.items)
              if (productById(i.productId).shop == 'aop')
                OrderLine(i.productId, productById(i.productId).name, 'piece', productById(i.productId).price.toDouble(), i.qty),
          ],
        );
      });
    },
  ),
];
