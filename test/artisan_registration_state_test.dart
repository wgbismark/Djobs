import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/app.dart';
import 'package:djobs/artisan/models/artisan_registration.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/theme_store.dart';

Map<String, dynamic> _reg(String next, {String title = 'T', String message = 'M', Map<String, dynamic>? again}) => {
  'state': next == 'none' ? 'approved' : 'rejected',
  'title': title,
  'message': message,
  'next_step': next,
  'register_again': ?again,
};

Map<String, dynamic> _profile(Map<String, dynamic>? registration, {String status = 'under_review'}) => {
  'id': 'artisan-id',
  'full_name': 'Ama Mensah',
  'status': status,
  'district': {'code': 'GA-ADN', 'name': 'Adentan'},
  'categories': ['plumbing'],
  'skills': [],
  'work_areas': ['Adenta'],
  'years_experience': 4,
  'kyc': {'status': 'rejected'},
  'registration': ?registration,
};

Future<SessionStore> _pump(WidgetTester tester, Map<String, dynamic> profile) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = DjobsApi(
    ApiClient(
      MemoryTokenStore(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/me/face-check')) {
          return http.Response(jsonEncode({'data': {'state': 'passed', 'needed_for': {'registration': false}}}), 200, headers: {'content-type': 'application/json'});
        }
        return http.Response(jsonEncode({'artisan': profile}), 200, headers: {'content-type': 'application/json'});
      }),
    ),
  );
  final session = SessionStore()..adopt({'id': 'user-id', 'phone': '0241234567'}, 'Ama Mensah', profile);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionStore>.value(value: session),
        ChangeNotifierProvider<ThemeStore>.value(value: ThemeStore()),
        ChangeNotifierProvider<WorkStore>.value(value: WorkStore()),
        Provider<DjobsApi>.value(value: api),
      ],
      child: const ArtisanApp(),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return session;
}

void main() {
  group('ArtisanRegistration.parse', () {
    test('null is not an artisan', () {
      expect(ArtisanRegistration.parse(null), isNull);
      expect(ArtisanRegistration.parse('x'), isNull);
    });

    test('reads every next_step, and an unknown one only shows the message', () {
      for (final n in ['wait', 'send_more', 'register_again', 'register_again_later', 'contact_support', 'none']) {
        expect(ArtisanRegistration.parse(_reg(n))!.nextStep, n);
      }
      expect(ArtisanRegistration.parse(_reg('something_new'))!.nextStep, 'wait');
    });

    test('register again only when allowed', () {
      final yes = ArtisanRegistration.parse(_reg('register_again', again: {'state': 'open', 'allowed': true, 'from': '2026-12-20T00:00:00Z'}))!;
      expect(yes.canRegisterAgain, isTrue);
      expect(yes.againFrom, DateTime.utc(2026, 12, 20));
      final no = ArtisanRegistration.parse(_reg('register_again', again: {'allowed': false}))!;
      expect(no.canRegisterAgain, isFalse);
      // register_again next to the registration (GET /artisans/me) counts too.
      final side = ArtisanRegistration.parse(_reg('register_again'), registerAgain: {'allowed': false})!;
      expect(side.canRegisterAgain, isFalse);
    });
  });

  group('SessionStore', () {
    test('registered on sign-in but no artisan record: never the registration form', () {
      final s = SessionStore()
        ..adopt({'id': 'u', 'artisan_registration': _reg('register_again_later')}, 'Ama', null);
      expect(s.me!.verification, Verification.submitted);
      expect(s.me!.registration!.nextStep, 'register_again_later');
    });

    test('not an artisan: the form', () {
      final s = SessionStore()..adopt({'id': 'u', 'artisan_registration': null}, 'Ama', null);
      expect(s.me!.verification, Verification.none);
    });

    test('next_step none is the normal artisan home', () {
      final s = SessionStore()..adopt({'id': 'u'}, 'Ama', _profile(_reg('none')));
      expect(s.me!.verification, Verification.verified);
    });

    test('a registered artisan without kyc or registration still never sees the form', () {
      final p = _profile(null)..remove('kyc');
      final s = SessionStore()..adopt({'id': 'u'}, 'Ama', p..['status'] = null);
      expect(s.me!.verification, Verification.submitted);
    });

    test('a fresh send drops the old registration answer', () {
      final s = SessionStore()..adopt({'id': 'u'}, 'Ama', _profile(_reg('register_again')));
      s.updateFromServerProfile(_profile(null), fresh: true);
      expect(s.me!.registration, isNull);
      expect(s.me!.verification, Verification.submitted);
    });
  });

  group('pending home', () {
    testWidgets('register_again: title and message as they are, and Register again', (tester) async {
      await _pump(
        tester,
        _profile(_reg('register_again', title: 'Your registration was not approved', message: 'Reason: blurry card. You can register again.')),
      );
      expect(find.text('Your registration was not approved'), findsOneWidget);
      expect(find.text('Reason: blurry card. You can register again.'), findsOneWidget);
      expect(find.text('Register again'), findsOneWidget);
      expect(find.text('Your profile'), findsOneWidget);
      expect(find.text('Verify your identity'), findsNothing); // never the form on its own
    });

    testWidgets('Register again opens the registration form, prefilled', (tester) async {
      final session = await _pump(tester, _profile(_reg('register_again', title: 'Not approved', message: 'Try again')));
      await tester.ensureVisible(find.text('Register again'));
      await tester.tap(find.text('Register again'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // The confirmation sheet's own button.
      await tester.tap(find.text('Register again').last);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(session.me!.verification, Verification.none);
    });

    testWidgets('register_again_later: message only', (tester) async {
      await _pump(tester, _profile(_reg('register_again_later', title: 'Not approved yet', message: 'You can register again from 3 January 2027.')));
      expect(find.text('You can register again from 3 January 2027.'), findsOneWidget);
      expect(find.text('Register again'), findsNothing);
      expect(find.text('Send what was asked'), findsNothing);
    });

    testWidgets('contact_support: message only', (tester) async {
      await _pump(tester, _profile(_reg('contact_support', title: 'Not approved', message: 'Please contact D-JOBS support.')));
      expect(find.text('Please contact D-JOBS support.'), findsOneWidget);
      expect(find.text('CONTACT SUPPORT'), findsOneWidget);
      expect(find.text('Register again'), findsNothing);
    });

    testWidgets('send_more: a button to send what was asked', (tester) async {
      await _pump(tester, _profile(_reg('send_more', title: 'One more document', message: 'Send a clearer photo of your certificate.')));
      expect(find.text('Send a clearer photo of your certificate.'), findsOneWidget);
      expect(find.text('Send what was asked'), findsOneWidget);
      expect(find.text('Register again'), findsNothing);
    });

    testWidgets('wait: message only', (tester) async {
      await _pump(tester, _profile(_reg('wait', title: 'Being checked', message: 'Your partner manager is checking your registration.')));
      expect(find.text('Your partner manager is checking your registration.'), findsOneWidget);
      expect(find.text('Register again'), findsNothing);
      expect(find.text('Send what was asked'), findsNothing);
      expect(find.text('Refresh status'), findsOneWidget);
    });
  });
}
