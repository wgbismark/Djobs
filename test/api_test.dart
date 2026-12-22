import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/artisan/state/session_store.dart';

http.Response reply(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  late MemoryTokenStore store;
  setUp(() async {
    store = MemoryTokenStore();
    await store.write('access', 'old');
    await store.write('refresh', 'r1');
  });

  test('calls that expire together share one refresh', () async {
    var refreshes = 0;
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/auth/refresh')) {
            refreshes++;
            return reply({'access_token': 'new', 'refresh_token': 'r2'});
          }
          return r.headers['Authorization'] == 'Bearer new'
              ? reply({'data': []})
              : reply({'title': 'Expired'}, 401);
        }),
      ),
    );
    await Future.wait([api.listMyJobs(), api.getPlans(), api.getMyShop()]);
    expect(refreshes, 1);
    expect(await store.read('refresh'), 'r2');
  });

  test('default API requests use the OpenAPI server URL', () async {
    Uri? requested;
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          requested = r.url;
          return reply({'data': {}});
        }),
      ),
    );

    await api.getMe();

    expect(requested, Uri.parse('https://api.domesticjobs.org/v1/me'));
  });

  test('phone OTP login uses the documented unauthenticated requests and saves tokens', () async {
    final requests = <http.Request>[];
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          requests.add(r);
          if (r.url.path.endsWith('/auth/otp')) {
            return reply({'expires_in': 300, 'resend_after': 28}, 202);
          }
          return reply({
            'token_type': 'Bearer',
            'access_token': 'new-access',
            'expires_at': '2026-12-15T13:00:00Z',
            'refresh_token': 'new-refresh',
            'refresh_expires_at': '2027-01-14T13:00:00Z',
            'user': {
              'id': 'user-id',
              'type': 'app',
              'phone': '0241234567',
              'email': null,
              'name': null,
              'locale': 'en',
              'staff': null,
            },
          }, 201);
        }),
      ),
    );

    final sent = await api.requestSignInCode('024 123 4567');
    final user = await api.verifySignInCode('024 123 4567', '123456');
    final verifyBody = jsonDecode(requests[1].body) as Json;

    expect(sent['resend_after'], 28);
    expect(requests.map((r) => (r.method, r.url.path)), [
      ('POST', '/v1/auth/otp'),
      ('POST', '/v1/auth/verify'),
    ]);
    expect(requests.every((r) => r.headers['Authorization'] == null), isTrue);
    expect(jsonDecode(requests[0].body), {'phone': '024 123 4567'});
    expect(verifyBody['device_id'], await store.read('device'));
    expect((user as Json)['id'], 'user-id');
    expect(await store.read('access'), 'new-access');
    expect(await store.read('refresh'), 'new-refresh');
  });

  test(
    'account restore preserves tokens through temporary server errors',
    () async {
      final account = AccountStore(
        DjobsApi(
          ApiClient(
            store,
            client: MockClient(
              (_) async => reply({'title': 'Unavailable'}, 503),
            ),
          ),
        ),
      );

      await account.restore();

      expect(account.user, isNull);
      expect(account.restoring, isFalse);
      expect(await store.read('refresh'), 'r1');
    },
  );

  test(
    'artisan logout clears saved tokens even when the account model is null',
    () async {
      var logoutCalls = 0;
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            expect(r.url.path, '/v1/auth/logout');
            expect(r.headers['Authorization'], 'Bearer old');
            logoutCalls++;
            return http.Response('', 204);
          }),
        ),
      );
      final account = AccountStore(api);
      final session = SessionStore()
        ..onSignOut = account.signOut
        ..adopt({'id': 'user-id'}, 'Artisan', null);

      await session.signOut();

      expect(session.me, isNull);
      expect(logoutCalls, 1);
      expect(await store.read('access'), isNull);
      expect(await store.read('refresh'), isNull);
    },
  );

  test('a dead refresh token signs out; being offline does not', () async {
    var out = 0, offline = true;
    final c = ApiClient(
      store,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/auth/refresh') && offline)
          throw http.ClientException('no route');
        return reply({'title': 'No'}, 401);
      }),
    )..onSignedOut = () => out++;
    await expectLater(
      c.get('/jobs'),
      throwsA(isA<ApiException>().having((e) => e.offline, 'offline', true)),
    );
    expect(await c.signedIn, isTrue);
    offline = false;
    await expectLater(
      c.get('/jobs'),
      throwsA(
        isA<ApiException>().having((e) => e.signedOut, 'signedOut', true),
      ),
    );
    expect((out, await c.signedIn), (1, false));
  });

  test('payments carry their key, and errors keep their fields', () async {
    String? key;
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          key = r.headers['Idempotency-Key'];
          return reply({
            'title': 'Invalid',
            'detail': 'Check the number — ₵',
            'code': 'VALIDATION_FAILED',
            'errors': {
              'msisdn': ['Not a Ghana number'],
            },
          }, 422);
        }),
      ),
    );
    await expectLater(
      api.tipArtisan('j', 500, const Wallet('mtn', '1'), key: 'abcdefgh'),
      throwsA(
        isA<ApiException>()
            .having(
              (e) => e.fields['msisdn']!.single,
              'field',
              'Not a Ghana number',
            )
            .having((e) => e.message, 'text', contains('₵')),
      ),
    );
    expect(key, 'abcdefgh');
  });

  test(
    'PUT, PATCH and DELETE send their HTTP verbs and idempotency keys',
    () async {
      final requests = <(String, String, String?)>[];
      final c = ApiClient(
        store,
        client: MockClient((r) async {
          requests.add((r.method, r.body, r.headers['Idempotency-Key']));
          return reply({'ok': true});
        }),
      );

      await c.put('/payout-account', body: {'method': 'momo'}, key: 'put-key');
      await c.patch(
        '/companies/c1',
        body: {'name': 'New name'},
        key: 'patch-key',
      );
      await c.delete('/favourites/a1', key: 'delete-key');

      expect(requests, [
        ('PUT', '{"method":"momo"}', 'put-key'),
        ('PATCH', '{"name":"New name"}', 'patch-key'),
        ('DELETE', '', 'delete-key'),
      ]);
    },
  );

  test(
    'assisted terms serialize helper fields, answers and the thumbprint upload',
    () async {
      String? path;
      String? body;
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            path = r.url.path;
            body = r.body;
            return reply({
              'data': {'accepted': true},
            });
          }),
        ),
      );

      await api.acceptTermsAssisted('customer', {
        'version': '2.2',
        'answers': [1, 0],
        'helper': {'kind': 'other', 'name': 'Helper', 'phone': '0241234567'},
      }, const ApiFile('mark', 'thumbprint.jpg', [1, 2, 3]));

      expect(path, '/v1/terms/customer/accept-assisted');
      expect(body, contains('name="answers[0]"'));
      expect(body, contains('name="answers[1]"'));
      expect(body, contains('name="helper[name]"'));
      expect(body, contains('filename="thumbprint.jpg"'));
      expect(body, contains('name="mark"'));
    },
  );

  test('new terms, payment, hire and business writes use the expected routes and verbs', () async {
    final requests = <(String, String)>[];
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          requests.add((r.method, r.url.path));
          return reply({'ok': true});
        }),
      ),
    );

    await api.acceptTerms('customer', {});
    await api.sendAssistedTermsCode({});
    await api.setPayoutAccount({});
    await api.setRefundWallet('refund-1', 'mtn', '0241234567');
    await api.offerHire({}, key: 'offer-key');
    await api.acceptHire('hire-1');
    await api.declineHire('hire-1');
    await api.cancelHire('hire-1', 'reason');
    await api.payHire(
      'hire-1',
      const Wallet('mtn', '0241234567'),
      key: 'pay-key',
    );
    await api.checkInHire('hire-1', 5.6, -0.2);
    await api.correctHireDay('hire-1', '2025-01-01', true);
    await api.endHire('hire-1', 'reason');
    await api.reviewHire('hire-1', 5);
    await api.askHireRequest('hire-1', 'leave');
    await api.answerHireRequest('hire-1', 'request-1', true);
    await api.saveHireProfile({});
    await api.joinBusiness('code');
    await api.quoteShift({});
    await api.bookShift({}, key: 'shift-key');
    await api.cancelShift('shift-1', 'reason');
    await api.approveTimesheet('place-1');
    await api.rateShiftWorker('place-1', 5);
    await api.addFavouriteWorker('artisan-1');
    await api.removeFavouriteWorker('artisan-1');
    await api.acceptShift('shift-1');
    await api.withdrawFromShift('place-1');
    await api.checkInShift('place-1', 'code', 5.6, -0.2);
    await api.checkOutShift('place-1', 'code', 5.6, -0.2);
    await api.disputeTimesheet('place-1', 'reason');
    await api.rateCompany('place-1', 5);
    await api.answerRoleInvitation('invite-1', true);

    expect(requests, [
      ('POST', '/v1/terms/customer/accept'),
      ('POST', '/v1/terms/assisted/code'),
      ('PUT', '/v1/artisan/payout-account'),
      ('PUT', '/v1/refunds/refund-1/wallet'),
      ('POST', '/v1/hires'),
      ('POST', '/v1/hires/hire-1/accept'),
      ('POST', '/v1/hires/hire-1/decline'),
      ('POST', '/v1/hires/hire-1/cancel'),
      ('POST', '/v1/hires/hire-1/pay'),
      ('POST', '/v1/hires/hire-1/check-in'),
      ('PUT', '/v1/hires/hire-1/days/2025-01-01'),
      ('POST', '/v1/hires/hire-1/end'),
      ('PUT', '/v1/hires/hire-1/review'),
      ('POST', '/v1/hires/hire-1/requests'),
      ('POST', '/v1/hires/hire-1/requests/request-1/answer'),
      ('PUT', '/v1/artisan/hire-profile'),
      ('POST', '/v1/business/join'),
      ('POST', '/v1/business/shifts/quote'),
      ('POST', '/v1/business/shifts'),
      ('POST', '/v1/business/shifts/shift-1/cancel'),
      ('POST', '/v1/business/timesheets/place-1/approve'),
      ('PUT', '/v1/business/timesheets/place-1/rating'),
      ('PUT', '/v1/business/favourites/artisan-1'),
      ('DELETE', '/v1/business/favourites/artisan-1'),
      ('POST', '/v1/shifts/shift-1/accept'),
      ('POST', '/v1/shift-places/place-1/withdraw'),
      ('POST', '/v1/shift-places/place-1/check-in'),
      ('POST', '/v1/shift-places/place-1/check-out'),
      ('POST', '/v1/shift-places/place-1/dispute'),
      ('PUT', '/v1/shift-places/place-1/company-rating'),
      ('POST', '/v1/artisan/roles/invite-1/answer'),
    ]);
  });

  test(
    'artisan KYC uploads use the documented file field and return document IDs',
    () async {
      String? path;
      String? body;
      String? key;
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            path = r.url.path;
            body = r.body;
            key = r.headers['Idempotency-Key'];
            return reply({
              'document': {'id': 'doc-uuid', 'kind': 'selfie'},
            }, 201);
          }),
        ),
      );

      final response = await api.uploadKycDocument(
        'selfie',
        const ApiFile('file', 'selfie.jpg', [1, 2, 3]),
        key: 'kyc-upload-key',
      );

      expect(path, '/v1/kyc/documents');
      expect(body, contains('name="kind"'));
      expect(body, contains('selfie'));
      expect(body, contains('name="file"; filename="selfie.jpg"'));
      expect(key, 'kyc-upload-key');
      expect((response['document'] as Json)['id'], 'doc-uuid');
    },
  );

  test(
    'artisan registration sends document IDs, GPS and an idempotency key',
    () async {
      String? path;
      String? body;
      String? key;
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            path = r.url.path;
            body = r.body;
            key = r.headers['Idempotency-Key'];
            return reply({
              'artisan': {
                'id': 'artisan-uuid',
                'status': 'under_review',
                'kyc': {'status': 'submitted'},
              },
            }, 201);
          }),
        ),
      );

      await api.registerArtisan({
        'full_name': 'Ama Mensah',
        'district': 'GA-ADN',
        'categories': ['plumbing'],
        'skills': ['leak-repair'],
        'new_skills': [
          {'name': 'Pump repairs', 'category': 'plumbing'},
        ],
        'work_areas': ['Adenta'],
        'years_experience': 4,
        'ghana_card_no': 'GHA-123456789-0',
        'documents': ['card-id', 'selfie-id', 'work-id'],
        'momo': {'network': 'mtn', 'number': '0241234567'},
        'terms_version': '2.2',
        'location': {'lat': 5.7, 'lng': -0.2},
        'partner_code': 'GA-AMA-0001-5',
      }, key: 'artisan-register-key');

      final sent = jsonDecode(body!) as Json;
      expect(path, '/v1/artisans/register');
      expect(key, 'artisan-register-key');
      expect(sent['documents'], ['card-id', 'selfie-id', 'work-id']);
      expect(sent['location'], {'lat': 5.7, 'lng': -0.2});
      expect(sent['device_id'], isNotEmpty);
      expect(sent['terms_version'], '2.2');
      expect(sent['partner_code'], 'GA-AMA-0001-5');
    },
  );

  test('artisan registration options and KYC resubmission use their contract routes', () async {
    final requests = <(String, String, String?)>[];
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          requests.add((r.method, r.url.path, r.headers['Idempotency-Key']));
          if (r.url.path.endsWith('/artisans/registration-options')) {
            return reply({
              'districts': [
                {'code': 'GA-ADN', 'name': 'Adenta', 'areas': null},
              ],
              'categories': [
                {'code': 'plumbing', 'name': 'Plumbing'},
              ],
              'skills': [
                {
                  'code': 'leak-repair',
                  'name': 'Leak repair',
                  'category': 'plumbing',
                },
              ],
              'terms_version': '2.2',
            });
          }
          if (r.url.path.endsWith('/artisans/partner-code')) {
            return reply({
              'data': {
                'business_name': 'Darko Ventures',
                'name': 'Yaw Darko',
                'account_code': 'GA-AMA-0001-5',
              },
            });
          }
          return reply({
            'artisan': {'id': 'artisan-uuid'},
          });
        }),
      ),
    );

    final options = ArtisanRegistrationOptions.fromJson(
      await api.getRegistrationOptions(),
    );
    await api.checkPartnerCode('GA-AMA-0001-5');
    await api.resubmitKyc(['new-selfie-id'], key: 'resubmit-key');

    expect(options.districts.single.code, 'GA-ADN');
    expect(options.skills.single.code, 'leak-repair');
    expect(options.termsVersion, '2.2');
    expect(requests, [
      ('GET', '/v1/artisans/registration-options', null),
      ('POST', '/v1/artisans/partner-code', null),
      ('POST', '/v1/artisans/me/resubmit', 'resubmit-key'),
    ]);
  });

  test(
    'profile photo upload, remove and withdraw use documented routes',
    () async {
      final requests = <(String, String, String?)>[];
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            requests.add((r.method, r.url.path, r.headers['Content-Type']));
            return reply({
              'data': {
                'photo_url': 'https://example.test/photo.jpg',
                'photo_change': null,
              },
            }, r.method == 'DELETE' ? 200 : 201);
          }),
        ),
      );

      await api.uploadMyPhoto(const ApiFile('photo', 'profile.jpg', [1, 2, 3]));
      await api.removeMyPhoto();
      await api.withdrawMyPhotoChange();

      expect(requests.map((r) => (r.$1, r.$2)).toList(), [
        ('POST', '/v1/me/photo'),
        ('DELETE', '/v1/me/photo'),
        ('DELETE', '/v1/me/photo-change'),
      ]);
    },
  );

  test(
    'face checks support camera and Amazon providers with session keys',
    () async {
      final paths = <(String, String)>[];
      final requestBodies = <String, String>{};
      final requestKeys = <String, String?>{};
      final api = DjobsApi(
        ApiClient(
          store,
          client: MockClient((r) async {
            paths.add((r.method, r.url.path));
            requestBodies[r.url.path + r.headers['content-type'].toString()] =
                r.body;
            requestKeys[r.url.path + r.headers['content-type'].toString()] =
                r.headers['Idempotency-Key'];
            return reply({
              'required': true,
              'needed_for': {'booking': true},
              'state': 'none',
              'tries_left': 3,
            }, r.method == 'POST' ? 201 : 200);
          }),
        ),
      );

      await api.getFaceCheck();
      await api.createFaceCheckSession(
        purpose: 'booking',
        key: 'face-session-key',
        ghanaCardNo: 'GHA-123456789-0',
      );
      await api.submitFaceCheck(
        purpose: 'booking',
        key: 'camera-check-key',
        selfie: const ApiFile('selfie', 'face.jpg', [1, 2, 3]),
        ghanaCardNo: 'GHA-123456789-0',
        fullName: 'Ama Mensah',
      );
      await api.submitFaceCheck(
        purpose: 'registration',
        key: 'amazon-check-key',
        ghanaCardNo: 'GHA-123456789-0',
        fullName: 'Ama Mensah',
      );

      expect(paths, [
        ('GET', '/v1/me/face-check'),
        ('POST', '/v1/me/face-check/session'),
        ('POST', '/v1/me/face-check'),
        ('POST', '/v1/me/face-check'),
      ]);
      final sessionContentType = requestBodies.keys.firstWhere(
        (key) => key.startsWith('/v1/me/face-check/session'),
      );
      final sessionBody =
          jsonDecode(requestBodies[sessionContentType]!) as Json;
      expect(sessionBody, {
        'purpose': 'booking',
        'consent': '1',
        'ghana_card_no': 'GHA-123456789-0',
      });
      expect(requestKeys[sessionContentType], 'face-session-key');

      final cameraContentType = requestBodies.keys.firstWhere(
        (key) =>
            key.startsWith('/v1/me/face-check') &&
            key.contains('multipart/form-data'),
      );
      expect(requestBodies[cameraContentType], contains('name="selfie"'));
      expect(requestBodies[cameraContentType], contains('filename="face.jpg"'));
      expect(
        requestBodies[cameraContentType],
        contains('name="ghana_card_no"'),
      );
      expect(requestBodies[cameraContentType], contains('name="full_name"'));
      expect(requestKeys[cameraContentType], 'camera-check-key');

      final amazonContentType = requestBodies.keys.firstWhere(
        (key) =>
            key.startsWith('/v1/me/face-checkapplication/json') &&
            key.contains('application/json'),
      );
      expect(jsonDecode(requestBodies[amazonContentType]!), {
        'purpose': 'registration',
        'consent': '1',
      });
      expect(requestKeys[amazonContentType], 'amazon-check-key');
    },
  );

  test('artisan partner manager change uses the documented routes', () async {
    final requests = <(String, String, Json?)>[];
    final api = DjobsApi(
      ApiClient(
        store,
        client: MockClient((r) async {
          Json? body;
          if (r.body.isNotEmpty) body = jsonDecode(r.body) as Json;
          requests.add((r.method, r.url.path, body));
          return reply({
            'artisan': {
              'id': 'artisan-uuid',
              'partner_manager_change': {
                'id': 'change-uuid',
                'status': 'waiting',
                'reason': 'I have moved to Tema',
              },
            },
          }, r.method == 'POST' ? 201 : 200);
        }),
      ),
    );

    await api.requestPartnerManagerChange(
      'GA-AMA-0001-5',
      'I have moved to Tema',
    );
    await api.withdrawPartnerManagerChange('change-uuid');

    expect(requests.length, 2);
    expect(requests[0].$1, 'POST');
    expect(requests[0].$2, '/v1/artisans/me/partner-manager-changes');
    expect(requests[0].$3, {
      'partner_code': 'GA-AMA-0001-5',
      'reason': 'I have moved to Tema',
    });
    expect(
      requests[1].$2,
      '/v1/artisans/me/partner-manager-changes/change-uuid/withdraw',
    );
  });
}
