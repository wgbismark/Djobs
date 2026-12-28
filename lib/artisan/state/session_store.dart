import 'package:flutter/foundation.dart';

import 'package:djobs/artisan/models/artisan_registration.dart';
import 'package:djobs/artisan/models/artisan_reference.dart';
import 'package:djobs/artisan/models/registration_options.dart' show tradeName;
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/data/dummy_data.dart' show livePhotos;

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

enum Verification { none, profileDone, submitted, verified }

/// A skill on the artisan's profile; [pending] = waiting for approval.
class ArtisanSkillItem {
  const ArtisanSkillItem(this.code, this.name, this.status);
  final String code, name, status;
  bool get pending => status == 'pending';
}

/// A trade on the artisan's profile, in their order (the first is the main one).
class ArtisanTrade {
  const ArtisanTrade(this.code, this.name, this.skills);
  final String code, name;
  final List<ArtisanSkillItem> skills;
  int get pendingCount => skills.where((s) => s.pending).length;

  TradePick toPick() => TradePick(
    code,
    skills: [for (final s in skills) if (s.code.isNotEmpty) s.code],
    newSkills: [for (final s in skills) if (s.code.isEmpty) s.name],
  );
}

/// The signed-in artisan.
class ArtisanProfile {
  String id, name, email, phone, trade;
  String tradeCode, districtCode, termsVersion;
  String regionCode = '';
  List<String> areas;
  List<String> skills;
  List<String> pendingSkills; // artisan-suggested, awaiting back-office review
  int years;
  String ghanaCard;
  String regId;
  String? kycStatus, kycInfoRequest, kycDecisionReason;
  String partnerManagerName = '';
  String partnerManagerCode = '';

  /// The partner manager's office phone (partner_manager block), for "Call".
  String partnerManagerPhone = '';

  /// The reference check (null until the server has said).
  ArtisanReference? reference;
  Map<String, dynamic>? partnerManagerChange;
  String? partnerManagerChangeAllowedFrom;
  String? photoUrl;
  Map<String, dynamic>? photoChange;

  /// Where the registration stands, in the server's words (null on older servers).
  ArtisanRegistration? registration;
  Verification verification;
  double? rating;
  int? jobsDone;
  int ratingsCount = 0;

  /// Every service the artisan offers (the first is the main one shown as [trade]).
  List<String> tradeCodes = [];

  /// Trades with their skills, as GET /artisans/me gives them.
  List<ArtisanTrade> trades = [];

  /// What was picked on "What work do you do?" (sent with the registration).
  List<TradePick> tradePicks = [];

  /// The server takes `trades` on register / PATCH (else the older flat fields).
  bool tradesShape = false;

  /// The 10 latest customer reviews and the star breakdown ("1"–"5"), from GET /artisans/me.
  List<Map<String, dynamic>> reviews = [];
  Map<String, int> ratingBreakdown = {};

  /// The name, Ghana Card or MoMo change waiting for D-JOBS staff (pending_detail_change).
  Map<String, dynamic>? pendingChange;
  ArtisanProfile({
    this.rating,
    this.jobsDone,
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.trade = 'Plumber',
    this.tradeCode = 'plumbing',
    this.districtCode = '',
    this.termsVersion = '',
    this.areas = const [],
    this.skills = const [],
    this.pendingSkills = const [],
    this.years = 0,
    this.ghanaCard = '',
    this.regId = '',
    this.kycStatus,
    this.kycInfoRequest,
    this.kycDecisionReason,
    this.verification = Verification.none,
  });
  String get first => name.split(' ').first;
  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((s) => s[0].toUpperCase())
      .join();
}

/// Auth + onboarding. Mock today; swap for the Identity & KYC service later.
class SessionStore extends ChangeNotifier {
  ArtisanProfile? me;
  bool busy = false;

  final _accounts = <String, (String, ArtisanProfile Function())>{
    'kwame@djobs.gh': (
      'password',
      () => ArtisanProfile(
        id: 'kwame',
        name: 'Kwame Mensah',
        email: 'kwame@djobs.gh',
        phone: '024 555 0127',
        trade: 'Plumber',
        areas: ['East Legon', 'Madina', 'Adenta'],
        skills: ['leak', 'tank', 'heater', 'toilet', 'drain'],
        years: 9,
        ghanaCard: 'GHA-712345678-9',
        regId: 'DJ-ACC-04127',
        verification: Verification.verified,
      ),
    ),
    'abena@djobs.gh': (
      'password',
      () => ArtisanProfile(
        id: 'abena',
        name: 'Abena Owusu',
        email: 'abena@djobs.gh',
        phone: '020 777 3380',
        trade: 'Plumber',
        areas: ['Madina', 'East Legon'],
        skills: ['leak', 'toilet', 'drain', 'heater'],
        years: 6,
        ghanaCard: 'GHA-723456789-0',
        regId: 'DJ-ACC-03380',
        verification: Verification.verified,
      ),
    ),
  };

  bool get signedIn => me != null;
  bool get verified => me?.verification == Verification.verified;

  Future<T> _run<T>(Future<T> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      await Future.delayed(const Duration(milliseconds: 900));
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) => _run(() async {
    final acc = _accounts[email.trim().toLowerCase()];
    if (acc == null)
      throw AuthException(
        'No artisan account for this email. Join D-JOBS instead?',
      );
    if (acc.$1 != password)
      throw AuthException('That password isn’t right. Try again or reset it.');
    me = acc.$2();
  });

  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) => _run(() async {
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key))
      throw AuthException(
        'An account with this email already exists. Sign in instead.',
      );
    final p = ArtisanProfile(
      id: 'new',
      name: name.trim(),
      email: key,
      phone: phone.trim(),
    );
    _accounts[key] = (password, () => p);
    me = p;
  });

  Future<bool> google() => _run(() async {
    me = ArtisanProfile(
      id: 'new',
      name: 'Kofi Asare',
      email: 'kofi.asare@gmail.com',
    );
    return true;
  });

  Future<void> resetPassword(String email) => _run(() async {});

  // ───── Onboarding ─────
  void saveProfile({
    String? name,
    required String trade,
    required String tradeCode,
    List<String> tradeCodes = const [],
    required String districtCode,
    String regionCode = '',
    required String termsVersion,
    required List<String> skills,
    required List<String> pending,
    required List<String> areas,
    required int years,
    List<TradePick> picks = const [],
    bool tradesShape = false,
  }) {
    final m = me!;
    if (name != null && name.trim().isNotEmpty) m.name = name.trim();
    m.tradePicks = [for (final p in picks) p.copy()];
    m.tradesShape = tradesShape;
    m.trade = trade;
    m.tradeCode = tradeCode;
    m.tradeCodes = tradeCodes.isEmpty ? [tradeCode] : [...tradeCodes];
    m.districtCode = districtCode;
    m.regionCode = regionCode;
    m.termsVersion = termsVersion;
    m.skills = skills;
    m.pendingSkills = pending;
    m.areas = areas;
    m.years = years;
    m.verification = Verification.profileDone;
    notifyListeners();
  }

  /// Registration step 2 → step 1, keeping everything already chosen.
  void backToProfile({String? ghanaCard}) {
    final m = me;
    if (m == null) return;
    if (ghanaCard != null) m.ghanaCard = ghanaCard;
    m.verification = Verification.none;
    notifyListeners();
  }

  /// [fresh]: just sent, so an older registration answer no longer applies.
  void updateFromServerProfile(Json profile, {String? ghanaCard, bool fresh = false}) {
    final m = me!;
    if (profile.containsKey('registration')) {
      m.registration = ArtisanRegistration.parse(profile['registration'], registerAgain: profile['register_again']);
    } else if (fresh) {
      m.registration = null;
    }
    final categoryCodes =
        (profile['categories'] as List?)?.whereType<String>().toList() ??
        const <String>[];
    final skills = _jsonRows(profile['skills']);
    final district = profile['district'] is Map
        ? Map<String, dynamic>.from(profile['district'] as Map)
        : const <String, dynamic>{};
    final kyc = profile['kyc'] is Map
        ? Map<String, dynamic>.from(profile['kyc'] as Map)
        : const <String, dynamic>{};
    final partner = profile['partner_manager'] is Map
        ? Map<String, dynamic>.from(profile['partner_manager'] as Map)
        : profile['partner'] is Map
        ? Map<String, dynamic>.from(profile['partner'] as Map)
        : const <String, dynamic>{};
    final status = profile['status'] as String?;
    final kycStatus = kyc['status'] as String?;
    final parsedTrades = _parseTrades(profile, categoryCodes, skills);
    final tradeCode =
        parsedTrades.firstOrNull?.code ?? categoryCodes.firstOrNull ?? m.tradeCode;
    if (profile['trades'] is List) m.tradesShape = true;
    m.trades = parsedTrades;
    m.tradeCodes = [for (final t in parsedTrades) t.code];

    m
      ..id = (profile['id'] as String?) ?? m.id
      ..name = (profile['full_name'] as String?) ?? m.name
      ..tradeCode = tradeCode
      ..trade = parsedTrades.firstOrNull?.name ?? _tradeName(tradeCode)
      ..districtCode = (district['code'] as String?) ?? m.districtCode
      ..areas =
          (profile['work_areas'] as List?)?.whereType<String>().toList() ??
          m.areas
      ..years = (profile['years_experience'] as num?)?.toInt() ?? m.years
      ..regId = (profile['registry_id'] as String?) ?? m.regId
      ..skills = [
        for (final t in parsedTrades)
          for (final s in t.skills)
            if (!s.pending && s.code.isNotEmpty) s.code,
      ]
      ..pendingSkills = [
        for (final t in parsedTrades)
          for (final s in t.skills)
            if (s.pending) s.name,
      ]
      ..kycStatus = kycStatus
      ..kycInfoRequest = kyc['info_request'] as String?
      ..kycDecisionReason = kyc['decision_reason'] as String?
      ..partnerManagerName =
          (partner['business_name'] as String?) ??
          (partner['name'] as String?) ??
          m.partnerManagerName
      ..partnerManagerCode =
          (partner['account_code'] as String?) ??
          (profile['partner_account_code'] as String?) ??
          m.partnerManagerCode
      ..partnerManagerPhone =
          '${partner['office_phone'] ?? partner['phone'] ?? partner['phone_number'] ?? ''}'.trim().isNotEmpty
          ? '${partner['office_phone'] ?? partner['phone'] ?? partner['phone_number']}'.trim()
          : m.partnerManagerPhone
      ..reference = profile.containsKey('reference')
          ? ArtisanReference.parse(profile['reference'])
          : m.reference
      ..pendingChange = profile['pending_detail_change'] is Map
          ? Map<String, dynamic>.from(profile['pending_detail_change'] as Map)
          : profile.containsKey('pending_detail_change')
          ? null
          : m.pendingChange
      ..partnerManagerChange = profile['partner_manager_change'] is Map
          ? Map<String, dynamic>.from(profile['partner_manager_change'] as Map)
          : null
      ..partnerManagerChangeAllowedFrom =
          profile['partner_manager_change_allowed_from'] as String?
      ..photoUrl = profile['photo_url'] as String?
      ..photoChange = profile['photo_change'] is Map
          ? Map<String, dynamic>.from(profile['photo_change'] as Map)
          : null
      ..verification = _verification(status, kycStatus, m.registration);
    if (ghanaCard != null) m.ghanaCard = ghanaCard;
    notifyListeners();
  }

  /// After asking for (or withdrawing) a detail change: the server's answer is the profile.
  /// GET /artisans/me/reference answered.
  void setReference(Object? raw) {
    final m = me;
    if (m == null) return;
    m.reference = ArtisanReference.parse(raw);
    notifyListeners();
  }

  void setPendingChange(Map<String, dynamic>? change) {

    me?.pendingChange = change;
    notifyListeners();
  }

  void updateSkills(List<String> skills, List<String> pending) {
    me!
      ..skills = skills
      ..pendingSkills = pending;
    notifyListeners();
  }

  /// Called on sign-out, to end the server sign-in too.
  Future<void> Function()? onSignOut;

  /// Signed in by the D-JOBS server; [p] is GET /artisans/me, or null if not registered.
  void adopt(Map<String, dynamic> u, String name, Map<String, dynamic>? p) {
    me = ArtisanProfile(
      id: (u['id'] as String?) ?? 'me',
      name:
          [
            p?['full_name'],
            p?['name'],
            p?['display_name'],
            u['name'],
            name,
          ].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull ??
          'Artisan',
      rating:
          ((p?['rating'] is Map
                      ? (p!['rating'] as Map)['average']
                      : p?['rating']) ??
                  p?['rating_avg'])
              is num
          ? (((p?['rating'] is Map
                            ? (p!['rating'] as Map)['average']
                            : p?['rating']) ??
                        p?['rating_avg'])
                    as num)
                .toDouble()
          : null,
      jobsDone: ((p?['jobs_count'] ?? p?['jobs_completed']) as num?)?.toInt(),
      email: (u['email'] as String?) ?? '',
      phone: (u['phone'] as String?) ?? '',
      trade: _tradeName(
        ((p?['categories'] as List?)?.whereType<String>().firstOrNull) ??
            'plumbing',
      ),
      tradeCode:
          ((p?['categories'] as List?)?.whereType<String>().firstOrNull) ??
          'plumbing',
      districtCode: p?['district'] is Map
          ? ((p!['district'] as Map)['code'] as String? ?? '')
          : '',
      areas: [...?(p?['work_areas'] as List?)?.cast<String>()],
      years: (p?['years_experience'] as num?)?.toInt() ?? 0,
      regId: (p?['registry_id'] as String?) ?? '',
      verification: p == null ? Verification.none : Verification.profileDone,
    );
    // Signed-in answers carry the registration too: someone who registered never sees the form again.
    final fromAccount = ArtisanRegistration.parse(u['artisan_registration']);
    me!.registration = fromAccount;
    if (p == null && fromAccount != null) {
      me!.verification = fromAccount.approved ? Verification.verified : Verification.submitted;
    }
    if (p != null) {
      updateFromServerProfile(p);
    } else {
      me!
        ..ratingsCount = (p?['ratings_count'] as num?)?.toInt() ?? 0
        ..reviews = [
          ...?(p?['reviews'] as List?)?.whereType<Map<String, dynamic>>(),
        ]
        ..ratingBreakdown = {
          for (final e
              in ((p?['rating_breakdown'] as Map?) ?? const {}).entries)
            '${e.key}': (e.value as num?)?.toInt() ?? 0,
        }
        ..pendingChange = p?['pending_detail_change'] as Map<String, dynamic>?;
      final photo = p?['photo_url'] as String?;
      if (photo != null) livePhotos[me!.id] = photo;
      notifyListeners();
    }
  }

  /// `trades` (new servers), else the categories plus flat skills (older servers).
  static List<ArtisanTrade> _parseTrades(
    Json profile,
    List<String> categoryCodes,
    List<Json> skills,
  ) {
    String str(Object? v) => v is String ? v : (v == null ? '' : '$v');
    ArtisanSkillItem skillOf(Json s) => ArtisanSkillItem(
      str(s['code']),
      str(s['name']).isEmpty ? str(s['code']) : str(s['name']),
      str(s['status']).isEmpty ? 'approved' : str(s['status']),
    );
    final raw = _jsonRows(profile['trades']);
    if (profile['trades'] is List) {
      return [
        for (final t in raw)
          if (str(t['code'] ?? t['trade']).isNotEmpty)
            ArtisanTrade(
              str(t['code'] ?? t['trade']),
              str(t['name']).isEmpty
                  ? tradeName(str(t['code'] ?? t['trade']))
                  : str(t['name']),
              [
                for (final s in _jsonRows(t['skills']))
                  if (str(s['name']).isNotEmpty || str(s['code']).isNotEmpty)
                    skillOf(s),
              ],
            ),
      ];
    }
    final codes = [...categoryCodes];
    for (final s in skills) {
      final c = str(s['category']);
      if (c.isNotEmpty && !codes.contains(c)) codes.add(c);
    }
    final loose = skills.where((s) => str(s['category']).isEmpty).toList();
    return [
      for (final (i, c) in codes.indexed)
        ArtisanTrade(c, tradeName(c), [
          for (final s in skills)
            if (str(s['category']) == c) skillOf(s),
          if (i == 0) ...loose.map(skillOf),
        ]),
    ];
  }

  static List<Json> _jsonRows(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Registered artisans never go back to the form on their own: only "Register again" does that.
  static Verification _verification(String? status, String? kycStatus, ArtisanRegistration? registration) {
    if (registration != null) {
      return registration.approved ? Verification.verified : Verification.submitted;
    }
    if (status == 'active') return Verification.verified;
    return Verification.submitted;
  }

  /// GET /me (or sign-in) said where the registration stands; used when GET /artisans/me has nothing.
  void applyAccountRegistration(Json user) {
    final m = me;
    final r = ArtisanRegistration.parse(user['artisan_registration']);
    if (m == null || r == null) return;
    m
      ..registration = r
      ..verification = r.approved ? Verification.verified : Verification.submitted;
    notifyListeners();
  }

  static String _tradeName(String code) => tradeName(code);

  Future<void> signOut() async {
    final endServerSession = onSignOut?.call();
    me = null;
    notifyListeners();
    await endServerSession;
  }

  /// After the server saved new work details.
  void updateWork({
    required String trade,
    required List<String> skills,
    required List<String> areas,
    required int years,
  }) {
    final m = me;
    if (m == null) return;
    m
      ..tradeCode = trade
      ..skills = skills
      ..areas = areas
      ..years = years;
    notifyListeners();
  }
}
