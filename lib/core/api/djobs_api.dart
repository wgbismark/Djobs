import 'package:djobs/core/api/api_client.dart';

/// Every endpoint the app uses, one method each, named after the API's
/// operationId. Money is in pesewas. [key] is an idempotency key: make one with
/// [ApiClient.newKey] per action and reuse it when retrying.
class DjobsApi {

  DjobsApi(this.c, {ApiClient? pay}) : pay = pay ?? c;
  final ApiClient c;

  /// Where payment calls go (the same server, unless PAY_API_URL points elsewhere).
  final ApiClient pay;

  // ───── sign-in ─────
  Future<Json> requestSignInCode(String phone) =>
      c.post('/auth/otp', body: {'phone': phone}, auth: false);

  Future<Json> verifySignInCode(String phone, String code) async {
    final r = await c.post(
      '/auth/verify',
      body: {'phone': phone, 'code': code, 'device_id': await c.deviceId()},
      auth: false,
    );
    await c.saveTokens(r);
    return r['user'] as Json;
  }

  Future<void> signOut() async {
    try {
      await c.post('/auth/logout');
    } on ApiException {
      // Signed out on this phone either way.
    } finally {
      await c.clearTokens();
    }
  }

  Future<Json> getMe() => c.get('/me');
  Future<Json> uploadMyPhoto(ApiFile photo) =>
      c.post('/me/photo', files: [photo]);
  Future<Json> removeMyPhoto() => c.delete('/me/photo');
  Future<Json> withdrawMyPhotoChange() => c.delete('/me/photo-change');
  Future<Json> getFaceCheck() => c.get('/me/face-check');
  Future<Json> createFaceCheckSession({
    required String purpose,
    required String key,
    String? ghanaCardNo,
    String? fullName,
  }) => c.post(
    '/me/face-check/session',
    body: {
      'purpose': purpose,
      'consent': '1',
      if (ghanaCardNo != null && ghanaCardNo.isNotEmpty)
        'ghana_card_no': ghanaCardNo,
      if (fullName != null && fullName.isNotEmpty) 'full_name': fullName,
    },
    key: key,
  );

  Future<Json> submitFaceCheck({
    required String purpose,
    required String key,
    ApiFile? selfie,
    List<ApiFile> frames = const [],
    String? ghanaCardNo,
    String? fullName,
  }) {
    final fields = {
      'purpose': purpose,
      'consent': '1',
      if (selfie != null && ghanaCardNo != null && ghanaCardNo.isNotEmpty)
        'ghana_card_no': ghanaCardNo,
      if (selfie != null && fullName != null && fullName.isNotEmpty)
        'full_name': fullName,
    };
    return c.post(
      '/me/face-check',
      body: selfie == null ? fields : null,
      form: selfie == null ? null : fields,
      files: selfie == null ? const [] : [selfie, ...frames.take(8)],
      key: key,
    );
  }

  /// Save the account's name (required before POST /jobs when user.name_required is true).
  Future<Json> updateMe(Json body) => c.patch('/me', body: body);
  Future<Json> getPublicPricing() => c.get('/public/pricing', auth: false);

  // ───── terms ─────
  /// The terms to agree to; [language] asks for them in that language when the server has it.
  Future<Json> getTerms(String role, {String? language}) => c.get(
    '/terms/${Uri.encodeComponent(role)}',
    query: {'language': ?language},
  );
  Future<Json> acceptTerms(String role, Json body) =>
      c.post('/terms/${Uri.encodeComponent(role)}/accept', body: body);
  Future<Json> sendAssistedTermsCode(Json helper) =>
      c.post('/terms/assisted/code', body: {'helper': helper});
  Future<Json> acceptTermsAssisted(String role, Json fields, ApiFile mark) =>
      c.post(
        '/terms/${Uri.encodeComponent(role)}/accept-assisted',
        form: _formFields(fields),
        files: [mark],
      );

  // ───── payment options ─────
  Future<Json> getPaymentOptions() => pay.get('/payments/options');
  Future<Json> getPayoutAccount() => c.get('/artisan/payout-account');
  Future<Json> setPayoutAccount(Json body) =>
      c.put('/artisan/payout-account', body: body);
  Future<Json> listMyRefunds() => c.get('/refunds');

  /// The customer's payments, newest first; status = pending | succeeded | failed | expired.
  Future<Json> listMyPayments({String? status}) =>
      pay.get('/payments', query: {'status': status});

  /// The artisan's payments (rides, plans and other prompts they paid), newest first.
  Future<Json> listArtisanPayments() => pay.get('/artisan/payments');
  Future<Json> setRefundWallet(String refund, String network, String msisdn) =>
      c.put(
        '/refunds/$refund/wallet',
        body: {'network': network, 'msisdn': msisdn},
      );

  // ───── joining as an artisan ─────
  /// Partner managers to choose from when registering without a code, nearest first
  /// (no phone numbers). All optional: the marked place, a district, a search (3+
  /// characters) and how many (1–20). you_are_a_partner_manager is set when the
  /// signed-in number belongs to a partner manager.
  Future<Json> nearbyPartnerManagers({double? lat, double? lng, String? district, String? search, int limit = 4}) => c.post(
    '/partner-managers/nearby',
    body: {
      if (lat != null && lng != null) 'lat': lat,
      if (lat != null && lng != null) 'lng': lng,
      if (district != null && district.isNotEmpty) 'district': district,
      if (search != null && search.trim().length >= 3) 'search': search.trim(),
      'limit': limit.clamp(1, 20),
    },
  );

  /// "Ask your partner manager for help": the latest 10 requests, and data.transfer.
  Future<Json> listHelpRequests() => c.get('/artisans/me/help-requests');

  /// 5–500 characters. 409 (with a message to show) without an active partner manager,
  /// or while the last request still waits for an answer.
  Future<Json> askPartnerManager(String message) =>
      c.post('/artisans/me/help-requests', body: {'message': message});

  Future<Json> checkPartnerCode(String partnerCode) =>
      c.post('/artisans/partner-code', body: {'partner_code': partnerCode});
  Future<Json> getRegistrationOptions() =>
      c.get('/artisans/registration-options');

  /// "Did you mean": up to 3 approved skills like [name] (2+ letters), best first.
  Future<Json> skillMatches(String name, {String? category}) => c.get(
    '/artisans/skill-matches',
    query: {'name': name, 'category': ?category},
  );
  Future<Json> uploadKycDocument(String kind, ApiFile file, {String? key}) =>
      c.post('/kyc/documents', form: {'kind': kind}, files: [file], key: key);
  Future<Json> registerArtisan(Json body, {String? key}) async => c.post(
    '/artisans/register',
    body: {...body, 'device_id': await c.deviceId()},
    key: key,
  );
  Future<Json> getMyArtisanProfile() => c.get('/artisans/me');

  // ───── notifications (the bell) ─────
  /// Newest first, 30 a page. [as]: customer, artisan or business (payments and staff
  /// messages show on every side). [unreadOnly]: unread only.
  Future<Json> listNotifications({String? as, bool unreadOnly = false, int page = 1}) => c.get(
    '/me/notifications',
    query: {'as': as, if (unreadOnly) 'unread': '1', if (page > 1) 'page': '$page'},
  );

  /// The number on the bell.
  Future<Json> unreadNotifications({String? as}) =>
      c.get('/me/notifications/unread', query: {'as': as});

  /// Mark one read when it's opened.
  Future<Json> markNotificationRead(String id) => c.post('/me/notifications/$id/read');

  /// "Mark all as read", for one side ([as]) or all.
  Future<Json> markAllNotificationsRead({String? as}) =>
      c.post('/me/notifications/read-all', body: {'as': ?as});

  /// Saves this phone's push token for the signed-in user (upsert by device_id).

  /// 404 until the backend adds it: the app then tries again on the next launch.
  Future<Json> registerDevice({
    required String token,
    required String platform,
    required String appVersion,
    required String deviceId,
  }) => c.post(
    '/me/devices',
    body: {
      'token': token,
      'platform': platform,
      'app_version': appVersion,
      'device_id': deviceId,
    },
  );

  /// Forgets this phone's push token (on sign-out).
  Future<Json> removeDevice(String deviceId) => c.delete('/me/devices/$deviceId');

  /// Where the reference check stands (the same block as in GET /artisans/me).

  Future<Json> getMyReference() => c.get('/artisans/me/reference');

  // ───── v1.0.3: profiles, cancels, chat, account closure, contact ─────

  /// An artisan's public profile, for a customer they quoted or worked for (else 404).
  /// photo_url is a 15-minute link: never store it.
  Future<Json> getArtisanProfile(String artisan) =>
      c.get('/artisans/${Uri.encodeComponent(artisan)}/profile');

  /// The artisan backs out while the job is accepted or on the way (409 after arriving).
  /// The response carries `cancels: {in_last_days, count, limit, paused}`.
  Future<Json> artisanCancel(String job, String reason) =>
      c.post('/jobs/$job/artisan-cancel', body: {'reason': reason});

  /// Messages after [after] (ids are in time order), and whether the chat is `open`.
  Future<Json> listMessages(String job, {String? after}) =>
      c.get('/jobs/$job/messages', query: {'after': after});
  Future<Json> sendText(String job, String text) =>
      c.post('/jobs/$job/messages', body: {'text': text});
  Future<Json> sendPhoto(String job, ApiFile file) =>
      c.post('/jobs/$job/messages', form: {'kind': 'photo'}, files: [file]);
  Future<Json> sendVoice(String job, ApiFile file, int seconds) => c.post(
    '/jobs/$job/messages',
    form: {'kind': 'voice', 'duration_seconds': '$seconds'},
    files: [file],
  );

  /// `{can_close, blockers, erase_after_days}`; blockers are sentences to show as they are.
  Future<Json> getClosure() => c.get('/me/closure');
  Future<Json> closeAccount({String? reason}) =>
      c.post('/me/closure', body: {'confirm': 'CLOSE', 'reason': ?reason});

  /// The contact form (also used by the website).
  Future<Json> sendEnquiry(Json body) =>
      c.post('/public/enquiries', body: {...body, 'website': ''}, auth: false);

  /// Services, skills, work areas or years of experience; takes effect at once.
  Future<Json> updateArtisanWork(Json changes) =>
      c.patch('/artisans/me', body: changes);

  /// Name, Ghana Card or MoMo number: D-JOBS staff approve it first; the artisan gets an SMS.
  Future<Json> requestDetailChange(Json body) =>
      c.post('/artisans/me/detail-changes', body: body);
  Future<Json> withdrawDetailChange(String change) =>
      c.post('/artisans/me/detail-changes/$change/withdraw');
  Future<Json> requestPartnerManagerChange(String partnerCode, String reason) =>
      c.post(
        '/artisans/me/partner-manager-changes',
        body: {'partner_code': partnerCode, 'reason': reason},
      );
  Future<Json> withdrawPartnerManagerChange(String change) =>
      c.post('/artisans/me/partner-manager-changes/$change/withdraw');
  Future<Json> resubmitKyc(List<String> documents, {String? key}) =>
      c.post('/artisans/me/resubmit', body: {'documents': documents}, key: key);

  // ───── customer jobs ─────
  Future<Json> suggestMatch(
    String description, {
    String? category,
    Json? location,
  }) => c.post(
    '/match/suggest',
    body: {
      'description': description,
      'category': ?category,
      'location': ?location,
    },
  );
  Future<Json> uploadJobMedia(String kind, ApiFile file, {int? seconds}) =>
      c.post(
        '/jobs/media',
        form: {
          'kind': kind,
          if (seconds != null) 'duration_seconds': '$seconds',
        },
        files: [file],
      );
  Future<Json> listMyJobs() => c.get('/jobs');
  Future<Json> requestJob(Json body, {required String key}) =>
      c.post('/jobs', body: body, key: key);
  Future<Json> getJob(String job) => c.get('/jobs/$job');
  Future<Json> getJobMedia(String media) =>
      c.get('/job-media/$media', auth: false);
  Future<Json> listEstimates(String job, {String sort = 'recommended'}) =>
      c.get('/jobs/$job/estimates', query: {'sort': sort});
  Future<Json> acceptEstimate(
    String job,
    String estimate,
    Wallet w, {
    required String key,
  }) => pay.post(
    '/jobs/$job/accept',
    body: {'estimate_id': estimate, ...w.json},
    key: key,
  );
  Future<Json> approveFeeRevision(
    String job, {
    Wallet? wallet,
    required String key,
  }) => pay.post(
    '/jobs/$job/revision/approve',
    body: {...?wallet?.json},
    key: key,
  );
  Future<Json> declineFeeRevision(String job) =>
      c.post('/jobs/$job/revision/decline');
  Future<Json> confirmJob(
    String job,
    int rating, {
    List<String> tags = const [],
    String? review,
    List<String> media = const [],
  }) => c.post(
    '/jobs/$job/confirm',
    body: {
      'rating': rating,
      'tags': tags,
      'review': ?review,
      if (media.isNotEmpty) 'media': media,
    },
  );

  /// The customer's photos of the finished work, while the job is completed or disputed.
  /// 409 once the job is confirmed.
  Future<Json> addAfterMedia(String job, List<String> media) =>
      c.post('/jobs/$job/after-media', body: {'media': media});
  Future<Json> tipArtisan(
    String job,
    int amount,
    Wallet w, {
    required String key,
  }) =>
      pay.post('/jobs/$job/tip', body: {'amount': amount, ...w.json}, key: key);
  Future<Json> cancelJob(String job, {String? reason}) =>
      c.post('/jobs/$job/cancel', body: {'reason': ?reason});
  Future<Json> getPayment(String payment) => pay.get('/payments/$payment');

  /// Development only: plays the customer approving or declining the PIN prompt
  /// (the server answers 404 once a real payments provider is connected).
  Future<Json> simulatePayment(String payment, {required bool approve}) =>
      pay.post(
        '/dev/payments/$payment/simulate',
        body: {'result': approve ? 'succeeded' : 'failed'},
      );

  // ───── artisan jobs ─────
  Future<Json> setPresence(bool online, {Json? location}) => c.post(
    '/artisan/presence',
    body: {'online': online, 'location': ?location},
  );
  Future<Json> listArtisanJobs(String view) =>
      c.get('/artisan/jobs', query: {'view': view});
  Future<Json> artisanEarnings() => c.get('/artisan/earnings');

  /// Withdraw from the wallet. Leave [amount] out to take everything available. [key] is the Idempotency-Key.
  Future<Json> withdraw({int? amount, required String key}) =>
      c.post('/artisan/withdrawals', body: {'amount': ?amount}, key: key);
  Future<Json> sendEstimate(
    String job,
    int amount, {
    String? note,
    int? etaMinutes,
  }) => c.post(
    '/jobs/$job/estimates',
    body: {'amount': amount, 'note': ?note, 'eta_minutes': ?etaMinutes},
  );

  /// Change a sent estimate until the customer books (the customer is told).
  Future<Json> updateMyEstimate(
    String job,
    int amount, {
    String? note,
    int? etaMinutes,
  }) => c.put(
    '/jobs/$job/estimates/mine',
    body: {'amount': amount, 'note': note, 'eta_minutes': ?etaMinutes},
  );

  /// Take a sent estimate back; the request returns to the artisan's New list.
  Future<Json> withdrawMyEstimate(String job) =>
      c.post('/jobs/$job/estimates/mine/withdraw');
  Future<Json> startTravel(String job, {bool ride = false}) =>
      c.post('/jobs/$job/travel', body: {'mode': ride ? 'ride' : 'own'});
  Future<Json> shareLocation(String job, double lat, double lng) =>
      c.post('/jobs/$job/location', body: {'lat': lat, 'lng': lng});
  Future<Json> markArrived(String job, double lat, double lng) =>
      c.post('/jobs/$job/arrive', body: {'lat': lat, 'lng': lng});
  Future<Json> startJob(String job) => c.post('/jobs/$job/start');
  Future<Json> reviseFee(String job, int fee, String reason) =>
      c.post('/jobs/$job/revise', body: {'fee': fee, 'reason': reason});
  /// Mark the work done, with the ids of the "work done" pictures (no body without any).
  Future<Json> completeJob(String job, {List<String> media = const []}) =>
      media.isEmpty
      ? c.post('/jobs/$job/complete')
      : c.post('/jobs/$job/complete', body: {'media': media});

  /// Undo the artisan's last step within 10 minutes; 409 when it's too late.
  Future<Json> undoStage(String job, String stage) =>
      c.post('/jobs/$job/undo', body: {'stage': stage});

  // ───── rides ─────
  Future<Json> listRideQuotes(String job, double lat, double lng) =>
      c.get('/jobs/$job/rides/quotes', query: {'lat': lat, 'lng': lng});
  Future<Json> listJobRides(String job) => c.get('/jobs/$job/rides');
  Future<Json> bookRide(
    String job,
    String partner,
    double lat,
    double lng, {
    Wallet? wallet,
    required String key,
  }) => pay.post(
    '/jobs/$job/rides',
    body: {'partner': partner, 'lat': lat, 'lng': lng, ...?wallet?.json},
    key: key,
  );

  // ───── materials ─────
  Future<Json> listMarketShops({String? category, String? q}) =>
      c.get('/market/shops', query: {'category': category, 'q': q});
  Future<Json> listMarketProducts(String shop, {String? q}) =>
      c.get('/market/shops/$shop/products', query: {'q': q});
  Future<Json> listJobMaterials(String job) => c.get('/jobs/$job/materials');
  Future<Json> estimateMaterials(
    String job,
    String shop,
    Map<String, int> items, {
    String? note,
  }) => c.post(
    '/jobs/$job/materials',
    body: {
      'shop_id': shop,
      'items': [
        for (final e in items.entries) {'product_id': e.key, 'qty': e.value},
      ],
      'note': ?note,
    },
  );
  Future<Json> withdrawMaterials(String job, String order) =>
      c.post('/jobs/$job/materials/$order/withdraw');
  Future<Json> approveMaterials(String job, String order) =>
      c.post('/jobs/$job/materials/$order/approve');
  Future<Json> declineMaterials(String job, String order, {String? reason}) =>
      c.post('/jobs/$job/materials/$order/decline', body: {'reason': ?reason});
  Future<Json> captureMaterialsPurchase(
    String job,
    String order, {
    required String invoiceNo,
    required String shopCode,
    required int tillTotal,
    required ApiFile photo,
  }) => c.post(
    '/jobs/$job/materials/$order/purchase',
    form: {
      'invoice_no': invoiceNo,
      'shop_code': shopCode,
      'till_total': '$tillTotal',
    },
    files: [photo],
  );
  Future<Json> decideMaterialsVariance(
    String job,
    String order,
    bool approve,
  ) => c.post(
    '/jobs/$job/materials/$order/variance',
    body: {'approve': approve},
  );
  Future<Json> deliverMaterials(
    String job,
    String order,
    ApiFile photo, {
    String? note,
  }) => c.post(
    '/jobs/$job/materials/$order/deliver',
    form: {'note': ?note},
    files: [photo],
  );
  Future<Json> confirmMaterials(
    String job,
    String order,
    Map<String, bool> checks,
  ) => c.post('/jobs/$job/materials/$order/confirm', body: {'checks': checks});
  Future<Json> payMaterials(
    String job,
    String order,
    Wallet w, {
    required String key,
  }) => pay.post('/jobs/$job/materials/$order/pay', body: w.json, key: key);

  // ───── shop ─────
  Future<Json> uploadShopDocument(String kind, ApiFile file) =>
      c.post('/shops/documents', form: {'kind': kind}, files: [file]);
  Future<Json> applyShop(Json body) => c.post('/shops', body: body);
  Future<Json> getMyShop() => c.get('/shops/me');
  Future<Json> resubmitShop(List<String> documents) =>
      c.post('/shops/me/resubmit', body: {'documents': documents});
  Future<Json> listMyProducts({String? view}) =>
      c.get('/shops/me/products', query: {'view': view});
  Future<Json> addProduct(Map<String, String> fields, {ApiFile? photo}) =>
      c.post('/shops/me/products', form: fields, files: [?photo]);
  Future<Json> updateProduct(
    String product,
    Map<String, String> fields, {
    ApiFile? photo,
  }) => c.post('/shops/me/products/$product', form: fields, files: [?photo]);
  Future<Json> importProducts(ApiFile csv) =>
      c.post('/shops/me/products/import', files: [csv]);
  Future<Json> listMyShopOrders({String? view}) =>
      c.get('/shops/me/orders', query: {'view': view});
  Future<Json> getMyShopEarnings() => c.get('/shops/me/earnings');

  // ───── tax, training, plans ─────
  Future<Json> artisanTax({int? year}) =>
      c.get('/artisan/tax', query: {'year': year});
  Future<Json> linkTin() => c.post('/artisan/tax/tin', body: {'consent': true});
  Future<Json> uploadHeldPermit(ApiFile file) =>
      c.post('/artisan/tax/permits', files: [file]);
  Future<Json> getTraining() => c.get('/training');
  Future<Json> enrolInCourse(String course) =>
      c.post('/training/courses/$course/enrol');
  Future<Json> withdrawEnrolment(String enrolment) =>
      c.post('/training/enrolments/$enrolment/withdraw');
  Future<Json> sendCertificate(String enrolment, String number, ApiFile file) =>
      c.post(
        '/training/enrolments/$enrolment/certificate',
        form: {'number': number},
        files: [file],
      );
  Future<Json> getPlans() => c.get('/plans');
  Future<Json> subscribeToPlan(
    String plan, {
    Wallet? wallet,
    required String key,
  }) => pay.post('/plans/$plan/subscribe', body: {...?wallet?.json}, key: key);
  Future<Json> paySubscription(
    String sub, {
    Wallet? wallet,
    required String key,
  }) => pay.post('/subscriptions/$sub/pay', body: {...?wallet?.json}, key: key);
  Future<Json> cancelSubscription(String sub) =>
      c.post('/subscriptions/$sub/cancel');
  Future<Json> resumeSubscription(String sub) =>
      c.post('/subscriptions/$sub/resume');
  Future<Json> changeShopPlan(String sub, String plan) =>
      c.post('/subscriptions/$sub/change', body: {'plan': plan});

  // ───── hires ─────
  Future<Json> getHireOptions() => c.get('/hire/options');
  Future<Json> searchHireWorkers(String type, {bool? liveIn}) =>
      c.get('/hire/workers', query: {'type': type, 'live_in': liveIn});
  Future<Json> listHires() => c.get('/hires');
  Future<Json> offerHire(Json body, {required String key}) =>
      c.post('/hires', body: body, key: key);
  Future<Json> getHire(String hire) => c.get('/hires/$hire');
  Future<Json> acceptHire(String hire) => c.post('/hires/$hire/accept');
  Future<Json> declineHire(String hire, {String? reason}) =>
      c.post('/hires/$hire/decline', body: {'reason': ?reason});
  Future<Json> cancelHire(String hire, String reason) =>
      c.post('/hires/$hire/cancel', body: {'reason': reason});
  Future<Json> quoteHire(String hire, {int? periods}) =>
      c.get('/hires/$hire/quote', query: {'periods': periods});
  Future<Json> payHire(
    String hire,
    Wallet wallet, {
    int? periods,
    required String key,
  }) => pay.post(
    '/hires/$hire/pay',
    body: {'periods': ?periods, ...wallet.json},
    key: key,
  );
  Future<Json> checkInHire(String hire, double lat, double lng) =>
      c.post('/hires/$hire/check-in', body: {'lat': lat, 'lng': lng});
  Future<Json> correctHireDay(
    String hire,
    String date,
    bool present, {
    String? reason,
  }) => c.put(
    '/hires/$hire/days/$date',
    body: {'present': present, 'reason': ?reason},
  );
  Future<Json> endHire(
    String hire,
    String reason, {
    bool? workNotice,
    bool? replace,
  }) => c.post(
    '/hires/$hire/end',
    body: {'reason': reason, 'work_notice': ?workNotice, 'replace': ?replace},
  );
  Future<Json> reviewHire(String hire, int rating, {String? note}) =>
      c.put('/hires/$hire/review', body: {'rating': rating, 'note': ?note});
  Future<Json> askHireRequest(String hire, String kind, {Json? details}) =>
      c.post('/hires/$hire/requests', body: {'kind': kind, ...?details});
  Future<Json> answerHireRequest(String hire, String request, bool approve) =>
      c.post(
        '/hires/$hire/requests/$request/answer',
        body: {'approve': approve},
      );
  Future<Json> getHireProfile() => c.get('/artisan/hire-profile');
  Future<Json> saveHireProfile(Json body) =>
      c.put('/artisan/hire-profile', body: body);
  Future<Json> listArtisanHires() => c.get('/artisan/hires');

  // ───── business and shift work ─────
  Future<Json> getBusiness() => c.get('/business');
  Future<Json> joinBusiness(String code) =>
      c.post('/business/join', body: {'code': code});
  Future<Json> quoteShift(Json body) =>
      c.post('/business/shifts/quote', body: body);
  Future<Json> listBusinessShifts({
    String? from,
    String? to,
    bool? timesheets,
  }) => c.get(
    '/business/shifts',
    query: {'from': from, 'to': to, 'timesheets': timesheets},
  );
  Future<Json> bookShift(Json body, {required String key}) =>
      c.post('/business/shifts', body: body, key: key);
  Future<Json> getBusinessShift(String shift) =>
      c.get('/business/shifts/$shift');
  Future<Json> cancelShift(String shift, String reason) =>
      c.post('/business/shifts/$shift/cancel', body: {'reason': reason});
  Future<Json> getSiteCode(String site) => c.get('/business/sites/$site/code');
  Future<Json> approveTimesheet(String place, {int? minutes, String? reason}) =>
      c.post(
        '/business/timesheets/$place/approve',
        body: {'minutes': ?minutes, 'reason': ?reason},
      );
  Future<Json> rateShiftWorker(String place, int rating) =>
      c.put('/business/timesheets/$place/rating', body: {'rating': rating});
  Future<Json> listFavouriteWorkers() => c.get('/business/favourites');
  Future<Json> addFavouriteWorker(String artisan) =>
      c.put('/business/favourites/$artisan');
  Future<Json> removeFavouriteWorker(String artisan) =>
      c.delete('/business/favourites/$artisan');
  Future<Json> listBusinessInvoices() => c.get('/business/invoices');
  Future<Json> listShiftOffers() => c.get('/artisan/shift-offers');
  Future<Json> listArtisanShifts() => c.get('/artisan/shifts');
  Future<Json> acceptShift(String shift) => c.post('/shifts/$shift/accept');
  Future<Json> withdrawFromShift(String place) =>
      c.post('/shift-places/$place/withdraw');
  Future<Json> checkInShift(
    String place,
    String code,
    double lat,
    double lng,
  ) => c.post(
    '/shift-places/$place/check-in',
    body: {'code': code, 'lat': lat, 'lng': lng},
  );
  Future<Json> checkOutShift(
    String place,
    String code,
    double lat,
    double lng,
  ) => c.post(
    '/shift-places/$place/check-out',
    body: {'code': code, 'lat': lat, 'lng': lng},
  );
  Future<Json> disputeTimesheet(String place, String reason) =>
      c.post('/shift-places/$place/dispute', body: {'reason': reason});
  Future<Json> rateCompany(String place, int rating) =>
      c.put('/shift-places/$place/company-rating', body: {'rating': rating});
  Future<Json> listRoleInvitations() => c.get('/artisan/roles');
  Future<Json> answerRoleInvitation(String invitation, bool interested) =>
      c.post(
        '/artisan/roles/$invitation/answer',
        body: {'interested': interested},
      );

  // ───── problems and live updates ─────
  Future<Json> listMyCases({String? job, bool general = false}) =>
      c.get('/cases', query: {'job': job, if (general) 'general': '1'});

  /// A complaint not about a job: type is account, app, payment, safety, quality or other.
  Future<Json> openGeneralCase(String type, String description, {String? as}) =>
      c.post(
        '/cases',
        body: {'type': type, 'description': description, 'as': ?as},
      );
  Future<Json> openCase(String job, String type, String description) => c.post(
    '/jobs/$job/cases',
    body: {'type': type, 'description': description},
  );
  Future<Json> getMyCase(String id) => c.get('/cases/$id');
  Future<Json> replyToCase(String id, String body) =>
      c.post('/cases/$id/messages', body: {'body': body});
  Future<Json> authoriseChannel(String socketId, String channel) => c.post(
    '/broadcasting/auth',
    form: {'socket_id': socketId, 'channel_name': channel},
  );
}

Map<String, String> _formFields(Json values) {
  final fields = <String, String>{};

  void add(String key, Object? value) {
    if (value == null) return;
    if (value is Map) {
      for (final entry in value.entries) {
        add('$key[${entry.key}]', entry.value);
      }
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) {
        add('$key[$i]', value[i]);
      }
    } else if (value is bool) {
      fields[key] = value ? '1' : '0';
    } else {
      fields[key] = '$value';
    }
  }

  for (final entry in values.entries) {
    add(entry.key, entry.value);
  }
  return fields;
}

/// How to pay: a mobile money wallet to prompt, or a card (the payment then
/// carries a checkout_url to open).
class Wallet {
  final String network, msisdn;

  /// [network] is mtn, telecel or airteltigo.
  const Wallet(this.network, this.msisdn);
  const Wallet.card() : network = 'card', msisdn = '';
  bool get isCard => network == 'card';
  Json get json =>
      isCard ? {'network': 'card'} : {'network': network, 'msisdn': msisdn};
}
