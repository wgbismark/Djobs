import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/app.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/state/theme_store.dart';

void main() {
  testWidgets('pending artisan opens a restricted home, not active job tools', (
    tester,
  ) async {
    final profile = <String, dynamic>{
      'id': 'artisan-id',
      'registry_id': null,
      'full_name': 'Ama Mensah',
      'status': 'under_review',
      'district': {'code': 'GA-ADN', 'name': 'Adentan'},
      'categories': ['plumbing'],
      'skills': [],
      'work_areas': ['Adenta'],
      'years_experience': 4,
      'momo': {'network': 'mtn', 'number': '024***0127'},
      'kyc': {
        'status': 'submitted',
        'submitted_at': '2026-12-15T10:00:00Z',
        'info_request': null,
        'decision_reason': null,
      },
    };
    final api = DjobsApi(
      ApiClient(
        MemoryTokenStore(),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'artisan': profile}),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
    );
    final session = SessionStore()
      ..adopt({'id': 'user-id', 'phone': '0241234567'}, 'Ama Mensah', profile);
    final theme = ThemeStore();
    final work = WorkStore();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionStore>.value(value: session),
          ChangeNotifierProvider<ThemeStore>.value(value: theme),
          ChangeNotifierProvider<WorkStore>.value(value: work),
          Provider<DjobsApi>.value(value: api),
        ],
        child: const ArtisanApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Artisan home'), findsOneWidget);
    expect(find.text('Welcome, Ama.'), findsOneWidget);
    expect(find.text('IN REVIEW'), findsOneWidget);
    expect(find.text('Jobs'), findsNothing);
    expect(find.text('Earnings'), findsNothing);

    work.dispose();
    session.dispose();
    theme.dispose();
  });

  testWidgets('logout button clears the saved session and returns to welcome', (
    tester,
  ) async {
    final profile = <String, dynamic>{
      'id': 'artisan-id',
      'registry_id': null,
      'full_name': 'Ama Mensah',
      'status': 'under_review',
      'district': {'code': 'GA-ADN', 'name': 'Adentan'},
      'categories': ['plumbing'],
      'skills': [],
      'work_areas': ['Adenta'],
      'years_experience': 4,
      'momo': {'network': 'mtn', 'number': '024***0127'},
      'kyc': {
        'status': 'submitted',
        'submitted_at': '2026-12-15T10:00:00Z',
        'info_request': null,
        'decision_reason': null,
      },
    };
    final tokens = MemoryTokenStore();
    await tokens.write('access', 'access-token');
    await tokens.write('refresh', 'refresh-token');
    var logoutCalls = 0;
    final api = DjobsApi(
      ApiClient(
        tokens,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/auth/logout')) {
            logoutCalls++;
            expect(r.headers['Authorization'], 'Bearer access-token');
            return http.Response('', 204);
          }
          return http.Response(
            jsonEncode({'artisan': profile}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    final account = AccountStore(api)..user = {'id': 'user-id'};
    final session = SessionStore()
      ..onSignOut = account.signOut
      ..adopt({'id': 'user-id'}, 'Ama Mensah', profile);
    final theme = ThemeStore();
    final work = WorkStore();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionStore>.value(value: session),
          ChangeNotifierProvider<AccountStore>.value(value: account),
          ChangeNotifierProvider<ThemeStore>.value(value: theme),
          ChangeNotifierProvider<WorkStore>.value(value: work),
          Provider<DjobsApi>.value(value: api),
        ],
        child: const ArtisanApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(Symbols.logout_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Grow your work\nwith D-JOBS.'), findsOneWidget);
    expect(logoutCalls, 1);
    expect(await tokens.read('access'), isNull);
    expect(await tokens.read('refresh'), isNull);

    work.dispose();
    session.dispose();
    theme.dispose();
    account.dispose();
  });
}
