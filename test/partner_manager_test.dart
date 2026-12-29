import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/profile/help_requests_screen.dart';
import 'package:djobs/artisan/widgets/partner_manager_picker.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';

http.Response _j(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json'});

final _pms = [
  {'pm_account_id': 'p1', 'name': 'Kofi Mensah', 'business_name': 'Mensah Works', 'account_code': 'GA-ADE-0001-6', 'district': {'code': 'GA-ADE', 'name': 'Adentan'}, 'area': 'Adentan', 'distance_m': 420},
  {'pm_account_id': 'p2', 'name': 'Ama Owusu', 'business_name': 'Owusu Hub', 'account_code': 'GA-LEK-0012-3', 'district': {'code': 'GA-LEK', 'name': 'Madina'}, 'area': 'Madina', 'distance_m': 2350},
];

TextEditingValue _fmt(String s) => PartnerCodeFormatter().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s));

void main() {
  group('the code', () {
    test('typed for them: capitals, dashes, letters and numbers only where they go', () {
      expect(_fmt('gaade00016').text, 'GA-ADE-0001-6');
      expect(_fmt('ga ade 0001 6').text, 'GA-ADE-0001-6');
      expect(_fmt('GA-ADE-0001-6').text, 'GA-ADE-0001-6');
      expect(_fmt('g4a').text, 'GA', reason: 'a number where a letter goes is dropped');
      expect(_fmt('gaadex1').text, 'GA-ADE-1', reason: 'a letter where a number goes is dropped');
      expect(_fmt('gaade000167777').text, 'GA-ADE-0001-6', reason: 'nothing past the end');
      expect(partnerCodeOk('GA-ADE-0001-6'), isTrue);
      expect(partnerCodeOk('GA-ADE-001-6'), isFalse);
    });

    test('partner_code or pm_account_id, never both; neither without a partner manager', () {
      expect(const PartnerChoice(mode: PartnerMode.code, code: 'GA-ADE-0001-6').body, {'partner_code': 'GA-ADE-0001-6'});
      expect(PartnerChoice(mode: PartnerMode.list, chosen: _pms.first).body, {'pm_account_id': 'p1'});
      expect(PartnerChoice(mode: PartnerMode.code, code: 'GA-ADE-0001-6', chosen: _pms.first).body.keys, ['partner_code']);
      expect(const PartnerChoice(mode: PartnerMode.none).body, isEmpty);
      expect(const PartnerChoice(mode: PartnerMode.none).ready, isTrue);
      expect(const PartnerChoice().ready, isFalse);
      expect(const PartnerChoice(mode: PartnerMode.code, code: 'GA-AD').ready, isFalse);
      expect(const PartnerChoice(mode: PartnerMode.code, code: 'GA-ADE-0001-6', codeRefused: true).ready, isFalse);
      expect(const PartnerChoice(mode: PartnerMode.list).ready, isFalse);
    });
  });

  group('the step', () {
    late List<Map> bodies;
    DjobsApi api({bool fail = false}) => DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
      if (r.url.path.endsWith('/partner-managers/nearby')) {
        bodies.add(jsonDecode(r.body) as Map);
        if (fail) return _j({'title': 'x', 'detail': 'x'}, 500);
        return _j({'data': _pms, 'you_are_a_partner_manager': bodies.length == 1 ? {'title': 'You are a partner manager'} : null});
      }
      if (r.url.path.endsWith('/artisans/partner-code')) {
        return _j({'title': 'Invalid', 'detail': 'invalid', 'errors': {'partner_code': ['Check the code.']}}, 422);
      }
      return _j({'detail': 'Not found'}, 404);
    })));

    Future<PartnerChoice Function()> pump(WidgetTester t, DjobsApi a, {void Function(Map)? notice}) async {
      var c = const PartnerChoice();
      t.view.physicalSize = const Size(400, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(Provider<DjobsApi>.value(
        value: a,
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => SingleChildScrollView(
                child: PartnerManagerStep(choice: c, lat: 5.6, lng: -.2, district: 'GA-ADE', onChanged: (n) => set(() => c = n), onYouAreAPartnerManager: notice),
              ),
            ),
          ),
        ),
      ));
      return () => c;
    }

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('no code: the nearest list, choose one, tap again to unchoose; the notice shows once', (t) async {
      bodies = [];
      final notices = <Map>[];
      final get = await pump(t, api(), notice: notices.add);
      await t.tap(find.text('I don’t have a code'));
      await settle(t);
      expect(bodies.single, {'lat': 5.6, 'lng': -.2, 'district': 'GA-ADE', 'limit': 4});
      expect(find.text('Mensah Works'), findsOneWidget);
      expect(find.text('400 m'), findsOneWidget);
      expect(find.text('2.4 km'), findsOneWidget);
      expect(notices.length, 1);
      await t.tap(find.text('Owusu Hub'));
      await t.pump(const Duration(milliseconds: 300));
      expect(get().body, {'pm_account_id': 'p2'});
      await t.tap(find.text('Owusu Hub'));
      await t.pump(const Duration(milliseconds: 300));
      expect(get().chosen, isNull);
      expect(get().ready, isFalse);
    });

    testWidgets('search: waits for 3 letters, then asks with it', (t) async {
      bodies = [];
      await pump(t, api());
      await t.tap(find.text('I don’t have a code'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'ma');
      await settle(t);
      expect(find.text('Type at least 3 letters to search.'), findsOneWidget);
      expect(bodies.length, 1);
      await t.enterText(find.byType(TextField), 'mad');
      await settle(t);
      expect(bodies.last['search'], 'mad');
    });

    testWidgets('the list fails: a clear message with Try again', (t) async {
      bodies = [];
      await pump(t, api(fail: true));
      await t.tap(find.text('I don’t have a code'));
      await settle(t);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a code the server refuses is shown and blocks sending', (t) async {
      bodies = [];
      final get = await pump(t, api());
      await t.tap(find.text('I have a code'));
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(find.byType(TextField), 'gaxxx99999');
      await settle(t);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'GA-XXX-9999-9');
      expect(find.text('Check the code.'), findsOneWidget);
      expect(get().ready, isFalse);
    });

    testWidgets('continue without a partner manager, and back', (t) async {
      bodies = [];
      final get = await pump(t, api());
      await t.tap(find.text('Continue without a partner manager'));
      await t.pump(const Duration(milliseconds: 300));
      expect(get().mode, PartnerMode.none);
      expect(get().ready, isTrue);
      await t.tap(find.text('Continue without a partner manager'));
      await t.pump(const Duration(milliseconds: 300));
      expect(get().mode, PartnerMode.unset);
    });
  });

  group('ask your partner manager', () {
    Future<List<String>> run(WidgetTester t, http.Response Function(http.Request) answer) async {
      final calls = <String>[];
      final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async {
        calls.add('${r.method} ${r.body}');
        return answer(r);
      })));
      t.view.physicalSize = const Size(400, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(Provider<DjobsApi>.value(value: api, child: const MaterialApp(home: HelpRequestsScreen(managerName: 'Mensah Works'))));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 600));
      return calls;
    }

    testWidgets('send a question; it shows as waiting and the form waits too', (t) async {
      var sent = false;
      await run(t, (r) {
        if (r.method == 'POST') {
          sent = true;
          return _j({'data': {'id': 'h1', 'status': 'open', 'message': 'How do I withdraw?', 'created_at': '2026-12-29T10:00:00Z', 'due_at': '2026-12-31T10:00:00Z'}}, 201);
        }
        return _j({'data': {'help_requests': sent ? [{'id': 'h1', 'status': 'open', 'message': 'How do I withdraw?', 'created_at': '2026-12-29T10:00:00Z', 'due_at': '2026-12-31T10:00:00Z'}] : [], 'transfer': null}});
      });
      expect(find.text('No questions yet.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'How');
      await t.pump();
      await t.tap(find.text('Send'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Write at least 5 letters'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'How do I withdraw?');
      await t.pump();
      await t.tap(find.text('Send'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('WAITING'), findsOneWidget);
      expect(find.textContaining('Your last question is waiting for an answer'), findsOneWidget);
    });

    testWidgets('409 without a partner manager: the message as it is, and a way to D-JOBS support', (t) async {
      await run(t, (r) => r.method == 'POST'
          ? _j({'title': 'Conflict', 'detail': 'You don’t have an active partner manager. Contact D-JOBS support in the app.'}, 409)
          : _j({'data': {'help_requests': [], 'transfer': null}}));
      await t.enterText(find.byType(TextField), 'I need help with a job');
      await t.pump();
      await t.tap(find.text('Send'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('You don’t have an active partner manager. Contact D-JOBS support in the app.'), findsOneWidget);
      expect(find.text('Call D-JOBS support'), findsOneWidget);
    });

    testWidgets('loading fails: Try again', (t) async {
      await run(t, (r) => _j({'detail': 'Server trouble'}, 500));
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
