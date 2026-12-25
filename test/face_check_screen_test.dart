import 'dart:async';
import 'dart:typed_data';

import 'package:amplify_face_liveness/amplify_face_liveness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/face_capture_screen.dart';
import 'package:djobs/core/auth/face_check_screen.dart';

class _Api extends Fake implements DjobsApi {
  _Api(
    this.response, {
    this.session = const {'provider': 'camera'},
    this.submission = const {'state': 'passed'},
  });

  final Future<Json> response;
  final Json session;
  final Json submission;
  int sessionCalls = 0;
  int statusCalls = 0;
  int submissions = 0;
  ApiException? submissionError;
  String? sessionPurpose;
  String? sessionFullName;
  String? submittedPurpose;
  String? submittedFullName;
  String? submittedGhanaCardNo;
  String? submittedKey;
  final submittedKeys = <String>[];
  ApiFile? submittedSelfie;
  List<ApiFile> submittedFrames = const [];

  @override
  Future<Json> getFaceCheck() {
    statusCalls++;
    return response;
  }

  @override
  Future<Json> createFaceCheckSession({
    required String purpose,
    required String key,
    String? ghanaCardNo,
    String? fullName,
  }) async {
    sessionCalls++;
    sessionPurpose = purpose;
    sessionFullName = fullName;
    return session;
  }

  @override
  Future<Json> submitFaceCheck({
    required String purpose,
    required String key,
    ApiFile? selfie,
    List<ApiFile> frames = const [],
    String? ghanaCardNo,
    String? fullName,
  }) async {
    submissions++;
    submittedFrames = frames;
    submittedKeys.add(key);
    submittedPurpose = purpose;
    submittedFullName = fullName;
    submittedGhanaCardNo = ghanaCardNo;
    submittedKey = key;
    submittedSelfie = selfie;
    if (submissionError case final error?) throw error;
    return submission;
  }
}

class _Account extends Fake implements AccountStore {
  _Account([this.accountName = 'Test User']);

  final String accountName;

  @override
  String get name => accountName;

  @override
  Json? get user => {'name': accountName.isEmpty ? null : accountName};
}

class _Capture {
  _Capture([this.result]);

  final FaceCapture? result;
  int calls = 0;

  Future<FaceCapture?> call(BuildContext context) async {
    calls++;
    return result;
  }
}

Future<_Api> _open(
  WidgetTester tester,
  Future<Json> response, {
  _Capture? capture,
  Json session = const {'provider': 'camera'},
  Json submission = const {'state': 'passed'},
  String accountName = 'Test User',
  String purpose = 'booking',
  FaceLivenessLauncher? livenessLauncher,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  Provider.debugCheckInvalidValueType = null;
  final api = _Api(response, session: session, submission: submission);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<DjobsApi>.value(value: api),
        Provider<AccountStore>.value(value: _Account(accountName)),
      ],
      child: MaterialApp(
        home: FaceCheckScreen(
          purpose: purpose,
          capture: capture?.call,
          livenessLauncher: livenessLauncher,
        ),
      ),
    ),
  );
  return api;
}

Future<_Api> _show(
  WidgetTester tester,
  Json status, {
  _Capture? capture,
  Json session = const {'provider': 'camera'},
  Json submission = const {'state': 'passed'},
  String accountName = 'Test User',
  String purpose = 'booking',
  FaceLivenessLauncher? livenessLauncher,
}) async {
  final api = await _open(
    tester,
    Future.value(status),
    capture: capture,
    session: session,
    submission: submission,
    accountName: accountName,
    purpose: purpose,
    livenessLauncher: livenessLauncher,
  );
  await _settle(tester);
  return api;
}

Future<void> _consentAndStart(WidgetTester tester, String label) async {
  expect(find.byType(Checkbox), findsOneWidget);
  await tester.ensureVisible(find.byType(Checkbox));
  await tester.tap(find.byType(Checkbox));
  await _settle(tester);
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await _settle(tester);
}

void main() {
  testWidgets('loading', (tester) async {
    await _open(tester, Completer<Json>().future);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Start face check'), findsNothing);
  });

  testWidgets('consent gates camera session and front-camera capture', (
    tester,
  ) async {
    final capture = _Capture();
    final api = await _show(tester, {'state': 'none'}, capture: capture);

    await tester.tap(find.text('Start face check'));
    await _settle(tester);
    expect(api.sessionCalls, 0);
    expect(capture.calls, 0);

    await _consentAndStart(tester, 'Start face check');
    expect(api.sessionCalls, 1);
    expect(api.sessionPurpose, 'booking');
    expect(capture.calls, 1);
    expect(api.submissions, 0);
  });

  testWidgets('camera provider submits its capture after creating a session', (
    tester,
  ) async {
    final capture = _Capture(
      FaceCapture(Uint8List.fromList([1, 2, 3]), [
        for (var i = 0; i < 4; i++) Uint8List.fromList([i]),
      ]),
    );
    final api = await _show(tester, {'state': 'none'}, capture: capture);

    await _consentAndStart(tester, 'Start face check');

    expect(api.sessionCalls, 1);
    expect(api.submissions, 1);
    expect(api.submittedSelfie?.field, 'selfie');
    expect(api.submittedSelfie?.name, 'face-check.jpg');
    expect(api.submittedFrames.length, 4);
    expect(api.submittedFrames.every((f) => f.field == 'liveness[]'), isTrue);
    expect(api.submittedKey, isNotEmpty);
    expect(find.text('Face check passed'), findsOneWidget);
  });

  testWidgets('Amazon provider runs liveness and submits no selfie', (
    tester,
  ) async {
    final credentials = <String, dynamic>{
      'access_key_id': 'temporary-access',
      'secret_access_key': 'temporary-secret',
      'session_token': 'temporary-token',
      'expires_at': '2026-12-21T23:00:00Z',
    };
    String? passedSession;
    String? passedRegion;
    Json? passedCredentials;
    final api = await _show(
      tester,
      {'state': 'none'},
      session: {
        'provider': 'amazon',
        'session_id': 'liveness-session',
        'region': 'eu-west-1',
        'credentials': credentials,
      },
      submission: {
        'state': 'passed',
        'latest': {'message': 'Face verified.'},
      },
      livenessLauncher:
          ({required sessionId, required region, required credentials}) async {
            passedSession = sessionId;
            passedRegion = region;
            passedCredentials = credentials;
          },
    );

    await _consentAndStart(tester, 'Start face check');

    expect(passedSession, 'liveness-session');
    expect(passedRegion, 'eu-west-1');
    expect(passedCredentials, credentials);
    expect(api.sessionCalls, 1);
    expect(api.submissions, 1);
    expect(api.submittedSelfie, isNull);
    expect(api.submittedPurpose, 'booking');
    expect(api.submittedFullName, isNull);
    expect(api.submittedKey, isNotEmpty);
    expect(find.text('Face verified.'), findsOneWidget);
  });

  testWidgets('Amazon cancellation allows a fresh session without submitting', (
    tester,
  ) async {
    var launchCount = 0;
    final api = await _show(
      tester,
      {'state': 'none'},
      session: {
        'provider': 'amazon',
        'session_id': 'liveness-session',
        'region': 'eu-west-1',
        'credentials': const {},
      },
      livenessLauncher:
          ({required sessionId, required region, required credentials}) async {
            launchCount++;
            if (launchCount == 1) {
              throw const FaceLivenessException(
                code: FaceLivenessErrorCode.userCancelled,
                message: 'User cancelled.',
              );
            }
          },
    );

    await _consentAndStart(tester, 'Start face check');
    expect(find.textContaining('cancelled'), findsOneWidget);
    expect(api.submissions, 0);

    await tester.tap(find.text('Start face check'));
    await _settle(tester);
    expect(api.sessionCalls, 2);
    expect(api.submissions, 1);
  });

  testWidgets(
    'Amazon result retries reuse the same request without relaunching',
    (tester) async {
      var launchCount = 0;
      final api = await _show(
        tester,
        {'state': 'none'},
        session: {
          'provider': 'amazon',
          'session_id': 'liveness-session',
          'region': 'eu-west-1',
          'credentials': const {},
        },
        livenessLauncher:
            ({
              required sessionId,
              required region,
              required credentials,
            }) async {
              launchCount++;
            },
      );
      api.submissionError = const ApiException(503, 'Unavailable');

      await _consentAndStart(tester, 'Start face check');

      expect(api.submissions, 1);
      expect(find.text('Send result again'), findsOneWidget);
      final submittedKey = api.submittedKeys.single;
      api.submissionError = null;
      await tester.tap(find.text('Send result again'));
      await _settle(tester);

      expect(api.submissions, 2);
      expect(api.submittedKeys, [submittedKey, submittedKey]);
      expect(launchCount, 1);
      expect(api.submittedSelfie, isNull);
    },
  );

  testWidgets('an optional face check can be skipped', (tester) async {
    await _show(tester, {'required': false, 'state': 'none'});

    expect(
      find.text(
        'A face check is not required for this action right now. You can continue without one.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('missing Ghana Card blocks session creation', (tester) async {
    final api = await _show(tester, {
      'state': 'none',
      'ghana_card_needed': true,
    });

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'GHA-12');
    await _consentAndStart(tester, 'Start face check');

    expect(find.textContaining('valid Ghana Card'), findsWidgets);
    expect(api.sessionCalls, 0);
  });

  testWidgets('missing account name is collected only when needed', (
    tester,
  ) async {
    final api = await _show(
      tester,
      {'state': 'none'},
      accountName: '',
      capture: _Capture(),
    );
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Ama Mensah');
    await _consentAndStart(tester, 'Start face check');

    expect(api.sessionFullName, 'Ama Mensah');
  });

  testWidgets('passed check shows latest message and continue', (tester) async {
    await _show(tester, {
      'state': 'passed',
      'latest': {'problem': 'not_compared', 'message': 'All good.'},
    });

    expect(find.text('Face check passed'), findsOneWidget);
    expect(find.text('All good.'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('registration can continue while a check is under review', (
    tester,
  ) async {
    await _show(tester, {
      'state': 'review',
      'latest': {'message': 'Your check is being reviewed.'},
    }, purpose: 'registration');

    expect(find.text('You can continue your registration.'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Start face check'), findsNothing);
  });

  testWidgets('an in-review API error opens the face status screen', (
    tester,
  ) async {
    final api = _Api(
      Future.value({
        'latest': {
          'state': 'review',
          'message': 'Your request is waiting for review.',
        },
      }),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DjobsApi>.value(value: api),
          Provider<AccountStore>.value(value: _Account()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => handleFaceCheckError(
                  context,
                  const ApiException(
                    403,
                    'Waiting for review.',
                    code: 'FACE_CHECK_IN_REVIEW',
                    purpose: 'work',
                  ),
                ),
                child: const Text('Open face status'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open face status'));
    await _settle(tester);

    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(
      find.text('Your face check was sent. You don’t need to do anything now.'),
      findsOneWidget,
    );
    expect(find.text('Refresh status'), findsOneWidget);
  });

  testWidgets('latest state shows an in-progress request and can refresh', (
    tester,
  ) async {
    final api = await _show(tester, {
      'latest': {
        'state': 'checking',
        'message': 'Your request is being processed.',
      },
    });

    expect(find.text('Checking your face…'), findsOneWidget);
    expect(find.text('Please keep this screen open.'), findsOneWidget);
    expect(find.text('Refresh status'), findsOneWidget);
    expect(api.statusCalls, 1);

    await tester.tap(find.text('Refresh status'));
    await _settle(tester);

    expect(api.statusCalls, 2);
  });

  testWidgets('failed result displays server message and offers retry', (
    tester,
  ) async {
    final api = await _show(tester, {
      'state': 'failed',
      'tries_left': 2,
      'latest': {'message': 'Please try again.'},
    }, capture: _Capture());

    expect(find.text('Please try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await _consentAndStart(tester, 'Try again');
    expect(api.sessionCalls, 1);
  });

  for (final state in ['review', 'checking', 'rejected', 'asked']) {
    testWidgets('$state shows the latest message', (
      tester,
    ) async {
      await _show(tester, {
        'state': state,
        'latest': {'message': 'Server says $state'},
      });

      expect(
        find.text(
          state == 'review'
              ? 'Waiting for approval'
              : state == 'checking'
              ? 'Checking your face…'
              : 'Server says $state',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Start face check'),
        state == 'asked' ? findsOneWidget : findsNothing,
      );
    });
  }
  testWidgets('a picture that could not be used: its message, Try again, no tries left', (tester) async {
    await _show(tester, {
      'state': 'failed',
      'tries_left': 2,
      'latest': {
        'retake': true,
        'problem': 'too_dark',
        'message': 'Your picture is too dark. Turn on a light and try again.',
      },
    });
    expect(find.text('The picture is too dark'), findsOneWidget);
    expect(find.text('Your picture is too dark. Turn on a light and try again.'), findsOneWidget);
    expect(find.textContaining('tries left'), findsNothing);
    expect(find.textContaining('try left'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('No tries left'), findsNothing);
  });

  testWidgets('retake after a try: Try again opens the camera straight away', (tester) async {
    final capture = _Capture(
      FaceCapture(Uint8List.fromList([1, 2, 3]), [
        Uint8List.fromList([4]),
        Uint8List.fromList([5]),
        Uint8List.fromList([6]),
      ]),
    );
    final api = await _show(
      tester,
      {'state': 'none'},
      capture: capture,
      submission: {
        'state': 'failed',
        'latest': {'retake': true, 'problem': 'no_face', 'message': 'We could not see a face.'},
      },
    );
    await _consentAndStart(tester, 'Start face check');
    expect(capture.calls, 1);
    expect(find.text('We could not see a face.'), findsOneWidget);
    expect(find.text('We couldn’t see your face'), findsOneWidget);
    // Consent was given a moment ago: no checkbox again, straight to the camera.
    expect(find.byType(Checkbox), findsNothing);
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(capture.calls, 2);
    expect(api.submissions, 2);
  });
}

/// The intro oval pulses forever, so wait a fixed time instead of "until still".
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}
