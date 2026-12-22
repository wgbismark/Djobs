import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/artisan/screens/onboarding/partner_code_screen.dart';

class _Api extends Fake implements DjobsApi {
  _Api(this.check);

  final Future<Json> Function(String code) check;
  final codes = <String>[];

  @override
  Future<Json> checkPartnerCode(String code) {
    codes.add(code);
    return check(code);
  }
}

class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String result = 'not opened';

  Future<void> _open() async {
    final choice = await Navigator.of(context).push<PartnerCodeChoice>(
      MaterialPageRoute(builder: (_) => const PartnerCodeScreen()),
    );
    if (!mounted) return;
    setState(() {
      result = choice == null ? 'cancelled' : choice.partnerCode ?? 'skipped';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text(result),
        ElevatedButton(onPressed: _open, child: const Text('Open code step')),
      ],
    ),
  );
}

Future<void> _open(WidgetTester tester, _Api api) async {
  Provider.debugCheckInvalidValueType = null;
  await tester.pumpWidget(
    Provider<DjobsApi>.value(
      value: api,
      child: const MaterialApp(home: _Host()),
    ),
  );
  await tester.tap(find.text('Open code step'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Skip is always available and does not wait for code check', (
    tester,
  ) async {
    final pending = Completer<Json>();
    final api = _Api((_) => pending.future);
    await _open(tester, api);

    await tester.enterText(find.byType(TextField), 'GA-NPR-0001-5');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Skip'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('skipped'), findsOneWidget);

    pending.complete({
      'data': <String, Object?>{'name': 'Partner'},
    });
    await tester.pump();
  });

  testWidgets('auto-check shows manager details and confirms returned code', (
    tester,
  ) async {
    final api = _Api(
      (_) async => {
        'data': {
          'business_name': 'Brilliant Bairn Academy',
          'name': 'Annette Emefa Ackumey',
          'account_code': 'GA-NPR-0001-5',
          'district': {'name': 'Ningo-Prampram'},
          'office': {
            'address': 'Brilliant bairn academy, Dawhenya',
            'hours': 'Mon–Sat 8:00–17:00',
            'phone': '020 555 1234',
            'lat': 5.8,
            'lng': 0.1,
          },
        },
      },
    );
    await _open(tester, api);

    await tester.enterText(find.byType(TextField), 'ga-npr-0001-5');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(api.codes, ['ga-npr-0001-5']);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Brilliant Bairn Academy'), findsOneWidget);
    expect(find.text('Annette Emefa Ackumey'), findsOneWidget);
    expect(find.text('Ningo-Prampram · GA-NPR-0001-5'), findsOneWidget);
    expect(find.text('Brilliant bairn academy, Dawhenya'), findsOneWidget);
    expect(find.text('Mon–Sat 8:00–17:00'), findsOneWidget);
    expect(find.text('020 555 1234'), findsNothing);
    expect(find.textContaining('5.8'), findsNothing);

    await tester.tap(find.text('Yes, this is my partner manager'));
    await tester.pumpAndSettle();
    expect(find.text('GA-NPR-0001-5'), findsOneWidget);
  });

  testWidgets('422 field message is shown verbatim and Skip stays visible', (
    tester,
  ) async {
    final api = _Api(
      (_) async => throw const ApiException(
        422,
        'Invalid partner code.',
        fields: {
          'partner_code': ['partner code not active'],
        },
      ),
    );
    await _open(tester, api);

    await tester.enterText(find.byType(TextField), 'GA-NPR-0001-5');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(find.text('partner code not active'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('skipped'), findsOneWidget);
  });

  testWidgets('429 enforces a cooldown without hiding Skip', (tester) async {
    final api = _Api(
      (_) async => throw const ApiException(429, 'Too many attempts.'),
    );
    await _open(tester, api);

    await tester.enterText(find.byType(TextField), 'GA-NPR-0001-5');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(
      find.text('Too many tries. Please wait a minute before trying again.'),
      findsOneWidget,
    );
    expect(find.text('Try again in 60s'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
  });
}
