import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/profile_photo.dart';

/// Artisans cannot change their profile picture: the card shows a lock, and
/// there is no way to take or upload a new one.
void main() {
  Future<SessionStore> pumpCard(
    WidgetTester tester, {
    Map<String, dynamic>? photoChange,
  }) async {
    final api = DjobsApi(
      ApiClient(
        MemoryTokenStore(),
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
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
          'photo_change': ?photoChange,
        },
      );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionStore>.value(value: session),
          Provider<DjobsApi>.value(value: api),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: ArtisanProfilePhotoCard())),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    return session;
  }

  testWidgets('the picture is locked: lock stamp, Locked badge, no new photo button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final session = await pumpCard(tester);
    expect(find.text('Locked'), findsOneWidget);
    expect(find.byType(LockedPill), findsOneWidget);
    expect(find.byType(LockStamp), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Locked picture')), findsOneWidget);
    expect(find.textContaining('It cannot be changed'), findsOneWidget);
    expect(find.text('Take new photo'), findsNothing);
    expect(find.text('Withdraw request'), findsNothing);
    semantics.dispose();
    session.dispose();
  });

  testWidgets('an earlier request still waiting can be withdrawn, nothing new can be sent', (
    tester,
  ) async {
    final session = await pumpCard(
      tester,
      photoChange: {'status': 'pending', 'photo_url': 'https://example.invalid/new.jpg'},
    );
    expect(find.text('New picture waiting'), findsOneWidget);
    expect(find.text('Withdraw request'), findsOneWidget);
    expect(find.byType(LockStamp), findsOneWidget);
    expect(find.text('Take new photo'), findsNothing);
    session.dispose();
  });

  testWidgets('a turned-down request leaves just the locked picture', (tester) async {
    final session = await pumpCard(
      tester,
      photoChange: {'status': 'rejected', 'decision_note': 'Too dark'},
    );
    expect(find.text('Profile picture'), findsOneWidget);
    expect(find.text('Take new photo'), findsNothing);
    expect(find.text('Too dark'), findsNothing);
    expect(find.byType(LockStamp), findsOneWidget);
    session.dispose();
  });
}
