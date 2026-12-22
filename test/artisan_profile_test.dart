import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/profile/profile_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/state/theme_store.dart';

void main() {
  testWidgets('profile highlights the pending name change request', (
    tester,
  ) async {
    final api = DjobsApi(
      ApiClient(
        MemoryTokenStore(),
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
    final account = AccountStore(api)..user = {'id': 'user-1'};
    final session = SessionStore()
      ..adopt(
        {'id': 'user-1'},
        'Ama Mensah',
        {
          'id': 'artisan-1',
          'full_name': 'Ama Mensah',
          'status': 'active',
          'categories': ['plumbing'],
          'skills': [],
          'pending_detail_change': {
            'id': 'change-1',
            'status': 'pending',
            'proposed': {'full_name': 'Kofi Mensah'},
          },
        },
      );
    final theme = ThemeStore();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AccountStore>.value(value: account),
          ChangeNotifierProvider<SessionStore>.value(value: session),
          ChangeNotifierProvider<ThemeStore>.value(value: theme),
          Provider<DjobsApi>.value(value: api),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(session.me, isNotNull);
    expect(session.me!.pendingChange, isNotNull);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
    for (
      var i = 0;
      i < 5 && find.text('CHANGES AWAITING REVIEW').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.text('CHANGES AWAITING REVIEW'), findsOneWidget);
    expect(find.text('Name change request in review'), findsOneWidget);
    expect(find.text('Current name'), findsOneWidget);
    expect(find.text('Ama Mensah'), findsWidgets);
    expect(find.text('Requested name'), findsOneWidget);
    expect(find.text('Kofi Mensah'), findsOneWidget);
    expect(find.text('Withdraw request'), findsOneWidget);

    account.dispose();
    session.dispose();
    theme.dispose();
  });
}
