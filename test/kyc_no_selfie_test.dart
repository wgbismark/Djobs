import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/role_store.dart';

/// Artisan sign up has no separate selfie step: the face check's photo is used.
void main() {
  testWidgets('documents step shows the face check and no Selfie card', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = SessionStore()
      ..me = ArtisanProfile(id: 'a', name: 'Kwame Mensah', email: '', phone: '0244123456', districtCode: 'GA-ADE', termsVersion: '1');
    final api = DjobsApi(ApiClient(MemoryTokenStore(), client: MockClient((r) async => http.Response('{"detail":"Not found"}', 404, headers: {'content-type': 'application/json'}))));
    await t.pumpWidget(MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: api),
        ChangeNotifierProvider<SessionStore>.value(value: session),
        ChangeNotifierProvider<RoleStore>(create: (_) => RoleStore()),
      ],
      child: const MaterialApp(home: KycScreen()),
    ));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);

    expect(find.text('Step 1 · Face check'), findsOneWidget);
    expect(find.textContaining('No selfie needed'), findsOneWidget);
    expect(find.text('Selfie'), findsNothing);
    expect(find.textContaining('do the face check above instead'), findsNothing);
    expect(find.textContaining('take a selfie'), findsNothing);
    expect(find.text('Work photos'), findsOneWidget);
  });

  test('the missing list asks for the face check, not a selfie upload', () {
    final missing = artisanRegistrationMissingRequirements(
      resubmission: false,
      fullNameValid: true,
      ghanaCardValid: true,
      hasLocation: true,
      hasMobileMoneyNetwork: true,
      validMobileMoneyNumber: true,
      hasRegionOrDistrict: true,
      hasTrade: true,
      acceptedTerms: true,
      hasSelfie: false,
      workPhotoCount: 2,
      hasCertificate: false,
      resubmittedDocumentCount: 0,
    );
    expect(missing, ['Do the face check']);
  });
}
