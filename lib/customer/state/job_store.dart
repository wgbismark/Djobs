import 'dart:async';
import 'dart:io' show File, FileSystemException;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;
import 'package:flutter/painting.dart' show Color;

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:djobs/core/payments/payment_rules.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/customer/screens/request/attachments.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/data/work_media_rules.dart';

class AppNotice {
  final String title, body;
  final DateTime at = DateTime.now();
  AppNotice(this.title, this.body);
}

/// Holds the customer's jobs. Until the backend and artisan app exist, it
/// also plays the artisan side (bids, travel, fee update, materials) on timers.
/// Everything marked SIM must be replaced by API + WebSocket/push events.
class JobStore extends ChangeNotifier with WidgetsBindingObserver {
  JobStore({this.api}) {
    WidgetsBinding.instance.addObserver(this);
  }

  StreamSubscription<LiveEvent>? _live;

  /// Something changed on the server for this customer: refresh the job now, not at the next poll.
  void listen(Stream<LiveEvent> events) {
    _live?.cancel();
    _live = events.listen((e) {
      final j = job;
      if (j?.serverId == null || (e.jobId != null && e.jobId != j!.serverId))
        return;
      if (j!.status == JobStatus.open) {
        _syncOpen(j);
      } else {
        _refreshActive?.call();
      }
    });
  }

  /// Set while a booked job is followed: checks it now.
  Future<void> Function()? _refreshActive;

  /// A booking payment still being approved (the customer may have left the screen).
  Json? pendingPayment;
  Timer? _payPoll;
  final _paySince = Stopwatch();
  bool get paymentWaiting =>
      pendingPayment != null && !paymentFinal(pendingPayment!);

  /// "Accept and pay" shows only while the request is open and no payment is waiting.
  bool get canPay => job?.status == JobStatus.open && !paymentWaiting;

  /// Reload the followed request from the server (GET /jobs/{job}).
  Future<void> reloadOpen() async {
    final j = job;
    if (j != null && j.status == JobStatus.open) await _syncOpen(j);
  }

  /// Back in the app: look at the payment and the job again straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    if (paymentWaiting) _checkPayment();
    final j = job;
    if (j?.serverId != null && j!.status == JobStatus.open) _syncOpen(j);
  }

  void _followPayment(Json p) {
    pendingPayment = p;
    _paySince
      ..reset()
      ..start();
    _payPoll?.cancel();
    _payPoll = Timer(paymentPollGap(Duration.zero), _checkPayment);
    notifyListeners();
  }

  Future<void> _checkPayment() async {
    final p = pendingPayment, a = api;
    if (p == null || a == null) return;
    _payPoll?.cancel();
    try {
      final r = await a.getPayment('${p['id']}');
      pendingPayment = (r['data'] as Json?) ?? r;
    } on ApiException {
      // keep checking
    }
    final now = pendingPayment!;
    if (!paymentFinal(now)) {
      _payPoll = Timer(paymentPollGap(_paySince.elapsed), _checkPayment);
    } else {
      final j = job;
      if (paymentOk(now) && j != null) await _syncOpen(j);
      if (!paymentOk(now) && now['message'] != null)
        _notify(
          now['status'] == 'succeeded'
              ? 'Your money is being returned'
              : 'Payment didn’t go through',
          '${now['message']}',
        );
    }
    notifyListeners();
  }

  /// The server's view of an open request: new estimates, or that it was booked.
  Future<void> _syncOpen(Job j) async {
    final a = api, id = j.serverId;
    if (a == null || id == null || job != j) return;
    try {
      final d = ((await a.getJob(id))['data'] as Json?) ?? {};
      if (d['status'] == 'cancelled' && j.status == JobStatus.open) {
        j.status = JobStatus.cancelled;
        pendingPayment = null;
        _payPoll?.cancel();
        _notify('Request cancelled', '${j.serverRef ?? ''} was cancelled.');
        notifyListeners();
        return;
      }
      if (d['status'] != 'open' && j.status == JobStatus.open) {
        _adoptActive(j, d);
        return;
      }
      final pending = d['pending_payment'] as Json?;
      if (pending != null &&
          !paymentFinal(pending) &&
          pendingPayment?['id'] != pending['id'])
        _followPayment(pending);
      final n = (d['estimates_count'] as num?)?.toInt() ?? 0;
      if (n != j.serverEstimates) {
        j.serverEstimates = n;
        await _loadEstimates(j);
      }
      notifyListeners();
    } on ApiException {
      // try again next time
    }
  }

  /// A request that was booked (paid) on the server: show the artisan and follow the job.
  /// The job's own pin and, while on the way, the artisan's live position.
  void _pins(Job j, Json d) {
    final loc = d['location'];
    if (loc is Map && loc['lat'] is num) {
      j
        ..lat = (loc['lat'] as num).toDouble()
        ..lng = (loc['lng'] as num).toDouble();
    }
    final a = d['artisan_location'];
    if (a is Map && a['lat'] is num) {
      j
        ..artisanLat = (a['lat'] as num).toDouble()
        ..artisanLng = (a['lng'] as num).toDouble();
    }
  }

  /// The job's pictures and whether a complaint is open; true when something changed.
  bool _takeMedia(Job j, Json d) {
    var changed = false;
    final m = freshMedia(j.media, j.mediaAt, d['media']);
    if (m != null) {
      j
        ..media = m
        ..mediaAt = DateTime.now();
      changed = true;
    }
    if (d.containsKey('status')) {
      final disputed = d['status'] == 'disputed';
      if (disputed != j.disputed) {
        j.disputed = disputed;
        changed = true;
      }
    }
    return changed;
  }

  /// Fresh links for the job's pictures (they last 30 minutes), and any new ones.
  Future<void> refreshMedia() async {
    final j = job, a = api;
    if (j?.serverId == null || a == null) return;
    try {
      final d = ((await a.getJob(j!.serverId!))['data'] as Json?) ?? {};
      if (_takeMedia(j, d)) notifyListeners();
    } on ApiException catch (_) {}
  }

  /// The customer's photos of the finished work, while the job waits for them to
  /// confirm or has a complaint open. Null when sent, else the server's reason as it is.
  Future<String?> addAfterMedia(List<String> ids) async {
    final j = job, a = api;
    if (j?.serverId == null || a == null) {
      return 'Photos can be added only to a job booked on D-JOBS.';
    }
    try {
      await a
          .addAfterMedia(j!.serverId!, ids)
          .timeout(const Duration(seconds: 30));
    } on ApiException catch (e) {
      if (e.offline) {
        return 'No connection. Your pictures are kept: try again when you have data.';
      }
      return mediaProblem(e) ??
          (e.message.isEmpty ? 'Couldn’t add the photos. Please try again.' : e.message);
    } on TimeoutException {
      return 'D-JOBS is taking too long to answer. Check your connection and try again.';
    } catch (_) {
      return 'Couldn’t reach D-JOBS. Check your connection and try again.';
    }
    await refreshMedia();
    return null;
  }

  void _adoptActive(Job j, Json full) {
    _pins(j, full);
    _takeMedia(j, full);
    final w = full['artisan'] as Json?;
    final key = 'live:${w?['id'] ?? 'x'}';
    final name = '${w?['name'] ?? 'Your artisan'}';
    liveArtisans[key] ??= Artisan(
      id: key,
      name: name,
      first: name.split(' ').first,
      trade: categoryById(j.category).name,
      rating: ((w?['rating'] as num?) ?? 5).toDouble(),
      jobs: (w?['jobs_count'] as num?)?.toInt() ?? 0,
      area: 'Nearby',
      regId: '${w?['registry_id'] ?? ''}',
      tone: const Color(0xFF1C6E74),
    );
    final fee = (((full['fee'] as num?) ?? 0) / 100).round();
    final bid =
        j.bids.where((b) => b.artisanId == key).firstOrNull ??
        Bid(key, fee, null, '');
    if (j.status == JobStatus.open) accept(bid, 'MTN MoMo');
    pendingPayment = null;
    _payPoll?.cancel();
    _notify(
      'Booked',
      '${name.split(' ').first} is booked for ${j.serverRef}. Your money is held safely until the job is done.',
    );
    followLive();
  }

  /// When set and signed in, requests also go to the real D-JOBS server, so the
  /// back office sees them and real artisans nearby can send estimates.
  final DjobsApi? api;
  Timer? _poll;

  final _rand = Random();
  final List<Timer> _timers = [];

  Job? job;
  final List<Job> history = [];
  final List<AppNotice> inbox = [];

  /// Latest notification to show as an in-app toast.
  final notice = ValueNotifier<AppNotice?>(null);

  /// SIM: let the fake artisan move the job forward by itself.
  bool autoPlay = true;

  /// SIM: scenarios for the materials purchase.
  bool simPriceUp = false;
  bool simWrongCode = false;

  // Draft request
  String draftCategory = 'plumbing';
  String? draftDesc;

  /// What the customer needs in the service (skill codes, 1 to 5), picked on the booking screen.
  List<String> draftSkills = [];

  /// Skills the customer picked for each job (by job id), sent with POST /jobs.
  final Map<String, List<String>> _chosenSkills = {};

  String? pickedArtisan;

  void startDraft(String category, {String? desc, List<String>? skills}) {
    if (category != draftCategory) draftSkills = [];
    draftCategory = category;
    draftDesc = desc;
    if (skills != null) draftSkills = [...skills];
    notifyListeners();
  }

  void _notify(String title, String body) {
    final n = AppNotice(title, body);
    inbox.insert(0, n);
    notice.value = n;
  }

  void _after(int ms, VoidCallback f) {
    final t = Timer(Duration(milliseconds: ms), () {
      f();
      notifyListeners();
    });
    _timers.add(t);
  }

  void _clearTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  // ───────── Request & estimates ─────────

  /// Sends [j] to the server. [address] is "line, area" with its pin.
  Future<void> _send(Job j, {required Address? address}) async {
    final a = api;
    if (a == null || !await a.c.signedIn) return;
    _clearTimers(); // no demo estimates on a real request
    _address = address;
    j
      ..real = true
      ..bids.clear()
      ..serverError = null
      ..sending = true;
    notifyListeners();
    final area = address?.area ?? 'Accra';
    final at = address == null
        ? null
        : address.lat != null
        ? LatLng(address.lat!, address.lng!)
        : await Geo.find('${address.line}, ${address.area}');
    if (at == null) {
      j
        ..sending = false
        ..serverError = 'Not sent: we can’t find this address on the map. Open your service address, put the pin on your gate and save, then try again.';
      return notifyListeners();
    }
    var desc = j.desc;
    if (desc.length < 10) desc = '$desc (details in the photos and notes)';
    // The photos, video and voice note go up first; each keeps its id, so a retry
    // or an edit doesn't upload it again.
    final media = [..._media];
    j
      ..uploadTotal = media.length
      ..uploadDone = media.where((m) => m.uploadedId != null).length;
    notifyListeners();
    try {
      for (final m in media.where((m) => m.uploadedId == null)) {
        final bytes = await File(m.path).readAsBytes();
        final r = await a.uploadJobMedia(
          m.kind,
          ApiFile('file', m.name, bytes),
          seconds: m.kind == 'photo' ? null : m.seconds,
        );
        m.uploadedId =
            '${((r['media'] as Json?) ?? (r['data'] as Json?) ?? r)['id']}';
        j.uploadDone++;
        notifyListeners();
      }
    } on ApiException catch (e) {
      j
        ..sending = false
        ..serverError =
            'Not sent: a photo, video or voice note didn’t upload. ${e.offline ? 'Check your data, then try again.' : e.message}';
      return notifyListeners();
    } on FileSystemException {
      j
        ..sending = false
        ..serverError = 'Not sent: a file is no longer on this phone. Edit the request and add it again.';
      return notifyListeners();
    }
    try {
      // The server sends a request only to artisans with a matching skill: work them out
      // from the description (POST /match/suggest) and send them with it.
      var skills = [...?_chosenSkills[j.id]];
      if (skills.isEmpty) try {
        final m = await a.suggestMatch(
          desc.length > 1000 ? desc.substring(0, 1000) : desc,
          category: j.category,
          location: {'lat': at.latitude, 'lng': at.longitude},
        );
        skills = [
          for (final s in (m['skills'] as List? ?? const []).whereType<Json>())
            if (s['category'] == null || s['category'] == j.category)
              '${s['code']}',
        ].take(5).toList();
      } on ApiException catch (_) {}
      final r = await a.requestJob({
        'category': j.category,
        if (skills.isNotEmpty) 'skills': skills,
        'description': desc.length > 1000 ? desc.substring(0, 1000) : desc,
        'address': address == null ? area : '${address.line}, ${address.area}',
        'area': area.length > 80 ? area.substring(0, 80) : area,
        'location': {
          'lat': (j..lat = at.latitude).lat,
          'lng': (j..lng = at.longitude).lng,
        },
        if (media.isNotEmpty) 'media': [for (final m in media) m.uploadedId],
        'urgency': switch (j.urgency) {
          'As soon as possible' => 'now',
          'Today' => 'today',
          _ => 'this_week',
        },
      }, key: ApiClient.newKey());
      final d = (r['data'] as Json?) ?? r;
      j
        ..serverId = d['id'] as String?
        ..serverRef = d['ref'] as String?
        ..serverEstimates = (d['estimates_count'] as num?)?.toInt() ?? 0
        ..serverError = null;
      _notify(
        'Sent to D-JOBS',
        'Request ${j.serverRef ?? ''} is live. Verified artisans nearby can now send estimates.',
      );
      _watch(j);
    } on ApiException catch (e) {
      final skillsError = e.fields['skills']?.firstOrNull ??
          e.fields.entries
              .where((f) => f.key.startsWith('skills'))
              .expand((f) => f.value)
              .firstOrNull;
      j.serverError = e.offline
          ? 'Not sent: no connection. Check your data, then try again.'
          : skillsError != null
          ? 'Not sent: $skillsError Tap Edit to change what you need.'
          : e.code == 'FACE_CHECK_REQUIRED'
          ? 'FACE_CHECK_REQUIRED: ${e.message}'
          : e.code == 'FACE_CHECK_IN_REVIEW'
          ? 'FACE_CHECK_IN_REVIEW: ${e.message}'
          : e.code == 'FACE_CHECK_REFUSED'
          ? 'FACE_CHECK_REFUSED: ${e.message}'
          : 'Not sent: ${e.message}';
    } finally {
      j.sending = false;
      notifyListeners();
    }
  }

  Address? _address;

  /// What was attached to the request on this phone (for a retry or an edit).
  List<DraftMedia> _media = const [];
  List<DraftMedia> get media => List.unmodifiable(_media);

  /// Cancels the request or booking on the server. Null when done, or the server's reason.
  /// While no artisan is booked this is free; after that the call-out rules decide.
  Future<String?> cancelBooking({String? reason}) async {
    final j = job;
    if (j == null) return null;
    final sid = j.serverId;
    if (sid != null && api != null) {
      try {
        final r = await api!.cancelJob(sid, reason: reason);
        final d = (r['data'] as Json?) ?? r;
        final refunds = (d['refunds'] as List? ?? const []).whereType<Json>();
        if (refunds.isNotEmpty)
          j.refund = refunds
              .map((x) => ((x['amount'] as num?) ?? 0) / 100)
              .fold<double>(0, (a, b) => a + b);
      } on ApiException catch (e) {
        return e.offline
            ? 'No connection. Check your data, then try again.'
            : e.message;
      }
    }
    _poll?.cancel();
    _payPoll?.cancel();
    pendingPayment = null;
    if (j.status == JobStatus.open || sid == null) {
      j.status = JobStatus.cancelled;
      j.cancelledBy = 'customer';
      _clearTimers();
      _notify(
        'Request cancelled',
        '${j.serverRef ?? j.id} is withdrawn. Nobody was charged.',
      );
      notifyListeners();
      return null;
    }
    _cancelLocal(); // booked: the call-out summary on this phone
    return null;
  }

  /// "Edit": the API can't change a request, so the old one is withdrawn (free while no
  /// artisan is booked) and the changed one goes out as a new request.
  Future<String?> editAndResend({
    required String desc,
    required String urgency,
    required List<DraftMedia> media,
    Address? address,
    List<String>? skills,
  }) async {
    final j = job;
    if (j == null || j.status != JobStatus.open)
      return 'Only a request still waiting for estimates can be edited.';
    if (paymentWaiting)
      return 'A payment is waiting. Finish or close it first.';
    final err = await cancelBooking(reason: 'Edited by the customer');
    if (err != null) return err;
    draftCategory = j.category;
    submit(
      desc: desc,
      urgency: urgency,
      photos: media.where((m) => m.kind == 'photo').length,
      voice: media
          .where((m) => m.kind == 'voice')
          .fold(0, (a, m) => a + m.seconds),
      video: media
          .where((m) => m.kind == 'video')
          .fold(0, (a, m) => a + m.seconds),
      address: address,
      media: media,
      skills: skills ?? _chosenSkills[j.id],
    );
    return null;
  }

  /// Sends a request that failed again, with the address as it is now.
  Future<void> retrySend(Address? address) async {
    final j = job;
    if (j == null || j.serverId != null || j.sending) return;
    await _send(j, address: address ?? _address);
  }

  /// Keeps the server's estimate count fresh while the request is open.
  void _watch(Job j) {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (api == null ||
          j.serverId == null ||
          job != j ||
          j.status != JobStatus.open)
        return _poll?.cancel();
      _syncOpen(j);
    });
  }

  /// Estimate id on the server for each live bid (by its artisan key).
  final Map<String, String> liveEstimates = {};

  /// Turns the server's estimates into bids. Once real ones exist, the demo bids go.
  Future<void> _loadEstimates(Job j) async {
    final a = api, id = j.serverId;
    if (a == null || id == null) return;
    // Withdrawn estimates are no longer on offer.
    final rows = ((await a.listEstimates(id))['data'] as List? ?? const [])
        .whereType<Json>()
        .where((e) => e['status'] != 'withdrawn')
        .toList();
    final keep = {
      for (final e in rows) 'live:${(e['artisan'] as Json?)?['id'] ?? e['id']}',
    };
    final before = j.bids.length;
    j.bids.removeWhere(
      (b) => b.artisanId.startsWith('live:') && !keep.contains(b.artisanId),
    );
    if (j.bids.length != before) notifyListeners();
    if (rows.isEmpty) return;
    _clearTimers(); // no more demo estimates
    j.bids.removeWhere((b) => !b.artisanId.startsWith('live:'));
    for (final e in rows) {
      final w = (e['artisan'] as Json?) ?? const {};
      final key = 'live:${w['id'] ?? e['id']}';
      final amount = ((e['amount'] as num?) ?? 0) ~/ 100;
      if (e['changed_at'] != null) liveChanged.add(key);
      final at = j.bids.indexWhere((b) => b.artisanId == key);
      if (at >= 0) {
        // The artisan changed their price or note (PUT /jobs/{job}/estimates/mine).
        final old = j.bids[at];
        if (old.estimate != amount || old.note != e['note']) {
          j.bids[at] = Bid(
            key,
            amount,
            e['note'] as String?,
            old.eta,
            serviceFee: _cedis(e['service_fee']),
            total: _cedis(e['total']),
          );
          liveChanged.add(key);
          notifyListeners();
          _notify(
            'Estimate changed',
            '${liveArtisans[key]?.first ?? 'An artisan'} changed their estimate to ₵$amount.',
          );
        }
        continue;
      }
      final name = '${w['name'] ?? 'D-JOBS artisan'}';
      liveArtisans[key] = Artisan(
        id: key,
        name: name,
        first: name.split(' ').first,
        trade: categoryById(j.category).name,
        rating: ((w['rating'] as num?) ?? 0).toDouble(),
        jobs: (w['jobs_count'] as num?)?.toInt() ?? 0,
        years: (w['years_experience'] as num?)?.toInt() ?? 1,
        area: e['distance_m'] == null
            ? 'Nearby'
            : '${((e['distance_m'] as num) / 1000).toStringAsFixed(1)} km away',
        regId: '${w['registry_id'] ?? ''}',
        tone: const Color(0xFF1C6E74),
        skills: [for (final s in (w['skills'] as List? ?? const [])) '$s'],
        price: ((e['amount'] as num?) ?? 0) ~/ 100,
      );
      liveEstimates[key] = '${e['id']}';
      final photo = (w['photo_url'] ?? e['photo_url']) as String?;
      if (photo != null) livePhotos[key] = photo;
      if (e['pro'] == true) livePro.add(key);
      if (e['distance_m'] is num)
        liveDistance[key] = (e['distance_m'] as num).toInt();
      final eta = (e['eta_minutes'] as num?)?.toInt();
      j.bids.insert(
        0,
        Bid(
          key,
          ((e['amount'] as num?) ?? 0) ~/ 100,
          e['note'] as String?,
          eta == null ? 'Ready when you are' : 'Can come in $eta min',
          serviceFee: _cedis(e['service_fee']),
          total: _cedis(e['total']),
        ),
      );
      _notify(
        'New estimate',
        '${name.split(' ').first} sent an estimate of ₵${((e['amount'] as num?) ?? 0) ~/ 100}.',
      );
    }
  }

  /// Pays a real estimate into escrow: sends the PIN prompt; returns the payment to follow.
  /// Pays a real estimate into escrow with [key] (the same key when resending after a timeout).
  /// Returns the payment to follow; the store keeps following it if the customer leaves.
  Future<Json> acceptLive(Bid b, Wallet w, {required String key}) async {
    final j = job!;
    final Json r;
    try {
      r = await api!.acceptEstimate(
        j.serverId!,
        liveEstimates[b.artisanId]!,
        w,
        key: key,
      );
    } on ApiException catch (e) {
      if (e.status != 409) rethrow;
      // 409: a payment is still waiting on the phone (keep polling it), or the job moved on.
      await _syncOpen(j);
      if (paymentWaiting) return pendingPayment!;
      rethrow;
    }
    final p = (r['payment'] as Json?) ?? r;
    _followPayment(p);
    return p;
  }

  /// After a real payment: follow the job's status on the server instead of simulating it.
  void followLive() {
    final j = job;
    if (j == null || j.serverId == null) return;
    autoPlay = false;
    _clearTimers();
    _poll?.cancel();
    Future<void> check() async {
      if (job != j) return;
      try {
        final d = ((await api!.getJob(j.serverId!))['data'] as Json?) ?? {};
        j.cancelledBy = d['cancelled_by'] as String?;
        _pins(j, d);
        if (_takeMedia(j, d)) notifyListeners();
        // The artisan backed out: the money is refunded and the request goes out again.
        if (d['status'] == 'cancelled' &&
            j.cancelledBy == 'artisan' &&
            d['reposted_as'] != null) {
          await _moveToRepost(j, '${d['reposted_as']}');
          return;
        }
        final s = switch (d['status']) {
          'accepted' => JobStatus.accepted,
          'on_way' => JobStatus.onWay,
          'arrived' => JobStatus.arrived,
          'revision' => JobStatus.revision,
          'in_progress' => JobStatus.inProgress,
          'completed' => JobStatus.completed,
          'rated' => JobStatus.rated,
          'cancelled' => JobStatus.cancelled,
          _ => j.status,
        };
        if (s != j.status) {
          final back = s.index < j.status.index && s != JobStatus.cancelled;
          j.status = s;
          if (back) {
            _notify(
              '${artisan?.first ?? 'Your artisan'} undid a step',
              '${j.serverRef ?? ''}: the job is back to “${switch (s) {
                JobStatus.accepted => 'Booked',
                JobStatus.onWay => 'On the way',
                JobStatus.arrived => 'Arrived',
                JobStatus.inProgress => 'Work in progress',
                _ => 'an earlier step',
              }}”.',
            );
            notifyListeners();
            return;
          }
          _notify(switch (s) {
            JobStatus.onWay =>
              '${artisan?.first ?? 'Your artisan'} is on the way',
            JobStatus.arrived =>
              '${artisan?.first ?? 'Your artisan'} has arrived',
            JobStatus.inProgress => 'Work has started',
            JobStatus.completed => 'Job done: please confirm',
            JobStatus.cancelled =>
              j.cancelledBy == 'staff'
                  ? 'D-JOBS cancelled this job'
                  : 'Job cancelled',
            _ => 'Booking updated',
          }, '${j.serverRef ?? ''}');
          notifyListeners();
        }
      } on ApiException {
        // try again
      }
    }

    _refreshActive = check;
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => check());
  }

  /// Picks up the new request the server sent out after the artisan cancelled.
  Future<void> _moveToRepost(Job old, String newId) async {
    _poll?.cancel();
    _refreshActive = null;
    try {
      final d = ((await api!.getJob(newId))['data'] as Json?) ?? {};
      final j =
          Job(
              id: '${d['ref'] ?? old.id}',
              category: '${d['category'] ?? old.category}',
              desc: '${d['description'] ?? old.desc}',
              urgency: old.urgency,
              postedAt:
                  DateTime.tryParse('${d['created_at']}') ?? DateTime.now(),
            )
            ..real = true
            ..serverId = newId
            ..serverRef = '${d['ref'] ?? ''}'
            ..repostedFrom = old.serverRef;
      history.insert(0, old..status = JobStatus.cancelled);
      job = j;
      _notify(
        'Your artisan cancelled',
        'You’ll get all your money back. We’ve sent your request to other artisans nearby as ${j.serverRef}.',
      );
      notifyListeners();
      _watch(j);
    } on ApiException {
      old.status = JobStatus.cancelled;
      _notify(
        'Your artisan cancelled',
        'You’ll get all your money back. Your request has gone out to other artisans.',
      );
      notifyListeners();
    }
  }

  /// After sign-in: pick up the newest open or active booking from the server.
  Future<void> restoreFromServer() async {
    final a = api;
    if (a == null || !await a.c.signedIn) return;
    try {
      final rows = ((await a.listMyJobs())['data'] as List? ?? const [])
          .whereType<Json>()
          .toList();
      final d = rows
          .where((r) => !const ['rated', 'cancelled'].contains(r['status']))
          .firstOrNull;
      if (d == null) return;
      await follow(d);
    } on ApiException {
      // offline: keep whatever is on the phone
    }
  }

  /// Makes one of the customer's server requests (a GET /jobs row) the one this screen
  /// follows: its estimates, payment and tracking. The app follows one at a time.
  Future<void> follow(Json d) async {
    final a = api;
    if (a == null) return;
    if (job?.serverId == d['id']) return;
    try {
      _clearTimers();
      final j =
          Job(
              id: '${d['ref']}',
              category: '${d['category'] ?? 'handyman'}',
              desc: '${d['description'] ?? ''}',
              urgency: switch (d['urgency']) {
                'now' => 'As soon as possible',
                'today' => 'Today',
                _ => 'This week',
              },
              postedAt:
                  DateTime.tryParse('${d['created_at']}') ?? DateTime.now(),
            )
            ..real = true
            ..serverId = '${d['id']}'
            ..serverRef = '${d['ref']}'
            ..serverEstimates = (d['estimates_count'] as num?)?.toInt() ?? 0;
      job = j;
      if (d['status'] == 'open') {
        await _loadEstimates(j);
        await _syncOpen(j); // picks up a payment still waiting
        _watch(j);
      } else {
        final full = ((await a.getJob(j.serverId!))['data'] as Json?) ?? {};
        _adoptActive(j, full);
      }
      notifyListeners();
    } on ApiException {
      // offline: keep whatever is on the phone
    }
  }

  Job submit({
    required String desc,
    required String urgency,
    required int photos,
    required int voice,
    required int video,
    Address? address,
    List<DraftMedia> media = const [],
    List<String>? skills,
  }) {
    _clearTimers();
    _media = [...media];
    final m = matchJob(desc);
    final chosen = [...?skills].take(5).toList();
    final j = Job(
      id: 'DJB-${24800 + _rand.nextInt(900)}',
      category: draftCategory,
      desc: desc.isEmpty ? '(See voice note / video)' : desc,
      urgency: urgency,
      photos: photos,
      voiceSec: voice,
      videoSec: video,
      skills: chosen.isNotEmpty ? chosen : m.skills.map((s) => s.id).toList(),
      matched: m.pros.map((p) => p.artisan.id).toList(),
      postedAt: DateTime.now(),
    );
    if (chosen.isNotEmpty) _chosenSkills[j.id] = chosen;
    draftSkills = [];
    job = j;
    notifyListeners();
    _send(j, address: address);

    // SIM: competing estimates arrive over a few seconds.
    final ids = biddersByCategory[j.category] ?? const ['efo'];
    var delay = 1800;
    for (final id in ids) {
      delay += 1400 + _rand.nextInt(1400);
      _after(delay, () {
        if (job != j || j.status != JobStatus.open) return;
        final a = artisanById(id);
        final est = a.price;
        j.bids.add(Bid(a.id, est, a.bidNote, a.eta));
        _notify('New estimate', '${a.first} sent an estimate of ₵$est.');
      });
    }
    return j;
  }

  void pick(String artisanId) {
    pickedArtisan = artisanId;
    notifyListeners();
  }

  /// MoMo collection succeeded → escrow funded → accepted.
  void accept(Bid b, String network) {
    final j = job!;
    j.status = JobStatus.accepted;
    j.artisanId = b.artisanId;
    j.estimate = b.estimate;
    j.finalFee = b.estimate;
    j.fee = b.serviceFee ?? serviceFeeOn(b.estimate);
    j.paid = b.total ?? b.estimate + j.fee;
    j.network = network;
    notifyListeners();
    if (autoPlay) _after(6000, _simSetOff);
  }

  // ───────── SIM artisan steps ─────────

  Artisan? get artisan =>
      job?.artisanId == null ? null : artisanById(job!.artisanId!);

  void _simSetOff() {
    final j = job;
    if (j == null || j.status != JobStatus.accepted) return;
    j.ride = rides.first;
    j.status = JobStatus.onWay;
    _notify('On the way', '${artisan!.first} is coming by ${j.ride!.name}.');
    if (autoPlay) _after(7000, _simArrive);
  }

  void _simArrive() {
    final j = job;
    if (j == null || j.status != JobStatus.onWay) return;
    j.status = JobStatus.arrived;
    _notify(
      'Arrived',
      '${artisan!.first} has arrived and is inspecting the job.',
    );
    if (autoPlay) _after(5000, _simRevise);
  }

  void _simRevise() {
    final j = job;
    if (j == null || j.status != JobStatus.arrived) return;
    final newFee = j.finalFee + 80;
    j.revision = FeeRevision(
      newFee,
      'The trap joint is cracked and a 1 m section of waste pipe needs replacing. Extra hour of work.',
    );
    j.status = JobStatus.revision;
    _notify(
      'Fee update to approve',
      '${artisan!.first} updated the fee to ₵$newFee. Approve to start work.',
    );
  }

  void _simMaterialsEstimate() {
    final j = job;
    if (j == null || j.status != JobStatus.inProgress || j.materials != null)
      return;
    final items = const [MatItem('p2', 1), MatItem('p1', 2), MatItem('p3', 1)];
    final total = items.fold<double>(
      0,
      (s, it) => s + productById(it.productId).price * it.qty,
    );
    j.materials = Materials(
      estId: 'EST-${4100 + _rand.nextInt(800)}',
      items: items,
      total: total,
    );
    _notify(
      'Materials estimate',
      '${artisan!.first} listed materials · ₵${total.toInt()}. Nothing charged until delivery.',
    );
  }

  void _simPurchase() {
    final m = job?.materials;
    if (m == null || m.status != MatStatus.approved) return;
    m.codeMatched = !simWrongCode;
    if (simPriceUp) {
      m.revised = r2(m.total * 1.15 + 5);
      m.status = MatStatus.variance;
      _notify(
        'Price change to approve',
        'The shop price went up. ${artisan!.first} can’t buy until you approve.',
      );
      return;
    }
    m.status = MatStatus.purchased;
    _notify(
      'Materials bought',
      '${artisan!.first} is bringing them to you. You pay after delivery.',
    );
    if (autoPlay) _after(4500, _simDeliver);
  }

  void _simDeliver() {
    final m = job?.materials;
    if (m == null || m.status != MatStatus.purchased) return;
    m.status = MatStatus.delivered;
    _notify(
      'Materials delivered',
      '${artisan!.first} is checking the items now.',
    );
    if (autoPlay) _after(3500, _simConfirmMaterials);
  }

  void _simConfirmMaterials() {
    final m = job?.materials;
    if (m == null || m.status != MatStatus.delivered) return;
    m.status = MatStatus.confirmed;
    _notify(
      'Payment now due',
      '${artisan!.first} confirmed the materials. Tap to pay.',
    );
  }

  void _simComplete() {
    final j = job;
    if (j == null || j.status != JobStatus.inProgress) return;
    final ms = j.materials?.status;
    if (ms != null && ms != MatStatus.paid && ms != MatStatus.held)
      return; // spec: complete blocked
    j.status = JobStatus.completed;
    _notify('Marked complete', 'Please confirm and rate the job.');
  }

  /// SIM: one manual "next artisan step" for the demo panel.
  String? get nextSimLabel {
    final j = job;
    if (j == null) return null;
    final m = j.materials;
    switch (j.status) {
      case JobStatus.accepted:
        return 'Artisan sets off (Bolt)';
      case JobStatus.onWay:
        return 'Artisan arrives';
      case JobStatus.arrived:
        return 'Artisan updates the fee';
      case JobStatus.inProgress:
        if (m == null) return 'Artisan sends materials estimate';
        if (m.status == MatStatus.approved) return 'Artisan buys materials';
        if (m.status == MatStatus.purchased) return 'Materials delivered';
        if (m.status == MatStatus.delivered)
          return 'Artisan confirms materials';
        if (m.status == MatStatus.paid || m.status == MatStatus.held)
          return 'Artisan marks job complete';
        return null;
      default:
        return null;
    }
  }

  void simNext() {
    final j = job;
    if (j == null) return;
    final m = j.materials;
    switch (j.status) {
      case JobStatus.accepted:
        _simSetOff();
      case JobStatus.onWay:
        _simArrive();
      case JobStatus.arrived:
        _simRevise();
      case JobStatus.inProgress:
        if (m == null) {
          _simMaterialsEstimate();
        } else if (m.status == MatStatus.approved) {
          _simPurchase();
        } else if (m.status == MatStatus.purchased) {
          _simDeliver();
        } else if (m.status == MatStatus.delivered) {
          _simConfirmMaterials();
        } else {
          _simComplete();
        }
      default:
        break;
    }
    notifyListeners();
  }

  void setAutoPlay(bool v) {
    autoPlay = v;
    notifyListeners();
  }

  void setSim({bool? priceUp, bool? wrongCode}) {
    if (priceUp != null) simPriceUp = priceUp;
    if (wrongCode != null) simWrongCode = wrongCode;
    notifyListeners();
  }

  // ───────── Customer actions during the job ─────────

  void approveRevision() {
    final j = job!;
    final rv = j.revision!;
    final diff = rv.fee - j.finalFee;
    j.finalFee = rv.fee;
    j.paid += max(0, diff);
    j.revision = null;
    j.status = JobStatus.inProgress;
    notifyListeners();
    if (autoPlay) _after(5000, _simMaterialsEstimate);
  }

  void approveMaterials() {
    final m = job!.materials!;
    m.status = MatStatus.approved;
    notifyListeners();
    if (autoPlay) _after(4500, _simPurchase);
  }

  void approveVariance() {
    final m = job!.materials!;
    m.total = m.revised!;
    m.revised = null;
    m.status = MatStatus.purchased;
    notifyListeners();
    if (autoPlay) _after(4500, _simDeliver);
  }

  void declineVariance() {
    final m = job!.materials!;
    m.revised = null;
    m.status = MatStatus.approved;
    simPriceUp = false;
    notifyListeners();
    if (autoPlay) _after(4500, _simPurchase);
  }

  /// MP-10: a shop code mismatch holds the payment, customer not charged.
  void payMaterials() {
    final m = job!.materials!;
    if (!m.codeMatched) {
      m.status = MatStatus.held;
      m.caseId = 'DJ-${4400 + _rand.nextInt(99)}';
      _notify(
        'Payment held',
        'We couldn’t validate the shop. You have not been charged.',
      );
    } else {
      m.status = MatStatus.paid;
    }
    notifyListeners();
    if (autoPlay) _after(5000, _simComplete);
  }

  void cancel() {
    final sid = job?.serverId;
    if (sid != null)
      api
          ?.cancelJob(sid, reason: 'Cancelled in the app')
          .catchError((_) => <String, dynamic>{});
    _cancelLocal();
  }

  /// The call-out summary on this phone (the server already knows).
  void _cancelLocal() {
    _poll?.cancel();
    final j = job!;
    final co = calloutFor(j);
    j.callout = co;
    j.refund = j.paid - co.total;
    j.status = JobStatus.cancelled;
    _clearTimers();
    notifyListeners();
  }

  /// Null when confirmed, or why it failed (the customer can try again).
  /// [media]: the ids of the customer's photos of the finished work (none is fine).
  Future<String?> confirmAndRate(
    int stars, {
    List<String> media = const [],
  }) async {
    final j = job!;
    if (j.serverId != null && api != null) {
      try {
        await api!.confirmJob(j.serverId!, stars, media: media);
      } on ApiException catch (e) {
        // A refused picture list is shown exactly as the server says it.
        final m = mediaProblem(e);
        if (m != null) return m;
        if (e.offline) {
          return 'No connection. Check your data, then try again.';
        }
        return 'Couldn’t confirm the job${e.message.isEmpty ? '' : ': ${e.message}'}. Please try again.';

      } catch (_) {
        return 'Couldn’t reach D-JOBS. Check your connection and try again.';
      }
      _poll?.cancel();
    }
    j.rating = stars;
    j.status = JobStatus.rated;
    _clearTimers();
    notifyListeners();
    return null;
  }

  /// Pesewas from the server to cedis.
  static double? _cedis(Object? v) => v is num ? v / 100 : null;

  /// Move a finished (rated/cancelled) job into history.
  void archive() {
    final j = job;
    if (j != null && !j.isLive) {
      history.insert(0, j);
      job = null;
      notifyListeners();
    }
  }

  void clearNotice() => notice.value = null;

  void reset() {
    _clearTimers();
    job = null;
    history.clear();
    inbox.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _live?.cancel();
    _payPoll?.cancel();
    _clearTimers();
    super.dispose();
  }
}
