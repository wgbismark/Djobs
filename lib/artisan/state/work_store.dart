import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/work_media_rules.dart';
import 'package:djobs/core/data/rules.dart';

const varPct = 0.10, varAbs = 100;

enum ArtStatus {
  request,
  bidSent,
  accepted,
  onWay,
  arrived,
  revision,
  inProgress,
  completed,
  rated,
  cancelled,
}

class ArtJob {
  final String id,
      customer,
      customerPhoto,
      area,
      address,
      category,
      desc,
      urgency;
  final double km;
  final int photos, voiceSec, videoSec, suggested;
  ArtStatus status = ArtStatus.request;
  int estimate = 0, finalFee = 0;
  String? note;
  Ride? ride;
  FeeRevision? revision;
  Materials? materials;
  String? invoiceNo;
  Callout? callout;
  int? rating;

  /// Set for a real request from the D-JOBS server (its id and reference).
  String? serverId, serverRef;

  /// The server allows the artisan to back out now (accepted or on the way).
  bool canCancel = false;

  /// The job's photos and video (signed links, 30 minutes), each with its stage:
  /// the customer's "Before", the artisan's "Work done" and the customer's "After".
  List<Map<String, dynamic>> media = [];

  /// When [media]'s links were fetched.
  DateTime? mediaAt;
  ArtJob({
    required this.id,
    required this.customer,
    this.customerPhoto = '',
    required this.area,
    required this.address,
    required this.km,
    required this.category,
    required this.desc,
    required this.urgency,
    this.photos = 0,
    this.voiceSec = 0,
    this.videoSec = 0,
    this.suggested = 250,
  });

  /// Customers stay anonymous until booked: "the customer" mid-sentence…
  String get customerFirst =>
      customer == 'Customer' ? 'the customer' : customer.split(' ').first;

  /// …and "The customer" to start one.
  String get customerCap =>
      customer == 'Customer' ? 'The customer' : customer.split(' ').first;

  /// When the customer sent it (created_at); null for demo jobs.
  DateTime? postedAt;

  /// The customer's exact pin (ArtisanJob.location); null = no pin (booked by another artisan, or cancelled).
  LatLng? at;

  /// The step the artisan may still undo: {stage, until}. Null when there's nothing to undo.
  Map<String, dynamic>? undo;
  DateTime? get undoUntil =>
      DateTime.tryParse('${undo?['until'] ?? ''}')?.toLocal();

  /// "350 m", "2.4 km": never "0.0 km".
  String get kmLabel =>
      km < 1 ? '${max(50, (km * 1000 / 50).round() * 50)} m' : '$km km';

  /// "just now", "12 min ago", "3 h ago", "2 days ago".
  String get postedLabel {
    final t = postedAt;
    if (t == null) return 'posted 4 min ago';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'posted just now';
    if (d.inMinutes < 60) return 'posted ${d.inMinutes} min ago';
    if (d.inHours < 24) return 'posted ${d.inHours} h ago';
    return 'posted ${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
  }

  bool get active => const [
    ArtStatus.accepted,
    ArtStatus.onWay,
    ArtStatus.arrived,
    ArtStatus.revision,
    ArtStatus.inProgress,
    ArtStatus.completed,
  ].contains(status);
}

class Payout {
  final String jobId, customer, category;
  final DateTime at;
  final double labour, commission, materials;
  const Payout(
    this.jobId,
    this.customer,
    this.category,
    this.at,
    this.labour,
    this.commission,
    this.materials,
  );
  double get net => r2(labour - commission + materials);
}

Payout payoutFor(ArtJob j) {
  final cancelled = j.status == ArtStatus.cancelled;
  final labour = cancelled ? (j.callout?.total ?? 0) : j.finalFee.toDouble();
  final commission = cancelled ? 0.0 : r2(labour * commissionRate);
  final mats = j.materials?.status == MatStatus.paid ? j.materials!.total : 0.0;
  return Payout(
    j.id,
    j.customer,
    j.category,
    DateTime.now(),
    labour,
    commission,
    mats,
  );
}

/// Monthly plans an artisan can hold.
enum ArtisanPlan {
  artisanPro('Artisan Pro', planArtisanPro, [
    'Shown first to customers near you',
    'A Pro badge on your estimates',
  ]),
  marketPro('Market Pro', planMarketPro, [
    '5% off materials you list from D-JOBS shops',
  ]);

  const ArtisanPlan(this.label, this.fee, this.benefits);
  final String label;
  final int fee;
  final List<String> benefits;
}

enum PermitState { none, pending, accepted }

class Course {
  final String id, org, title, len, cost;
  final String? badge;
  double progress; // 0 = not enrolled, 1 = done
  Course(
    this.id,
    this.org,
    this.title,
    this.len,
    this.cost,
    this.badge, {
    this.progress = 0,
  });
}

class Notice {
  final String title, body;
  Notice(this.title, this.body);
}

/// The artisan's work: requests, the active job, materials, earnings, training.
/// Everything marked SIM stands in for the customer app + backend.
class WorkStore extends ChangeNotifier {
  final _rand = Random();
  final _timers = <Timer>[];

  bool online = true;
  ArtJob? job; // current request or active job
  final List<ArtJob> done = [];
  final notice = ValueNotifier<Notice?>(null);
  final List<Notice> inbox = [];

  // SIM switches
  bool simCustomerDeclinesFee = false;

  double balance = 1284.50;
  double pending = 0;
  final List<Payout> payouts = [
    Payout(
      'DJB-24711',
      'Yaa Darko',
      'plumbing',
      DateTime.now().subtract(const Duration(days: 1)),
      320,
      32,
      0,
    ),
    Payout(
      'DJB-24658',
      'Kojo Asante',
      'plumbing',
      DateTime.now().subtract(const Duration(days: 3)),
      450,
      45,
      156,
    ),
    Payout(
      'DJB-24590',
      'Efua Mensah',
      'plumbing',
      DateTime.now().subtract(const Duration(days: 6)),
      180,
      18,
      0,
    ),
    Payout(
      'DJB-24503',
      'Nii Okai',
      'plumbing',
      DateTime.now().subtract(const Duration(days: 9)),
      260,
      26,
      64,
    ),
  ];

  final courses = [
    Course(
      'nvti2',
      'NVTI',
      'Trade Test Grade II · Plumbing',
      '8 weekends · Madina centre',
      '₵450 · 50% sponsored by D-JOBS',
      'NVTI Grade II',
    ),
    Course(
      'solar',
      'TVET',
      'Solar PV installation · NC I',
      '6 weeks · Accra Technical',
      '₵600 · pay monthly',
      'CBT NC I · Solar',
    ),
    Course(
      'safety',
      'TVET',
      'Workplace safety & first aid',
      '2 days',
      'Free on Artisan Pro',
      'Safety certified',
      progress: .6,
    ),
    Course(
      'care',
      'D-JOBS',
      'Pricing jobs fairly & customer care',
      '45 min · in the app',
      'Free',
      null,
      progress: 1,
    ),
  ];

  /// Market cart: productId → qty.
  final Map<String, int> cart = {};

  int _reqIndex = 0;
  static final _requests = [
    () => ArtJob(
      id: 'DJB-24873',
      customer: 'Ama Asante',
      customerPhoto: '',
      area: 'East Legon',
      address: 'House 14, Lagos Avenue, East Legon',
      km: 2.1,
      category: 'plumbing',
      desc: 'Kitchen sink is leaking under the cabinet. Water collects every evening.',
      urgency: 'Today',
      photos: 2,
      voiceSec: 12,
      videoSec: 18,
      suggested: 280,
    ),
    () => ArtJob(
      id: 'DJB-24881',
      customer: 'Esi Quaye',
      area: 'Madina',
      address: 'Zongo Junction, Madina',
      km: 4.6,
      category: 'plumbing',
      desc:
          'Toilet keeps running after flushing, cistern makes noise all night.',
      urgency: 'This week',
      photos: 1,
      voiceSec: 9,
      suggested: 180,
    ),
    () => ArtJob(
      id: 'DJB-24894',
      customer: 'Kojo Badu',
      area: 'Adenta',
      address: 'SSNIT Flats, Adenta',
      km: 6.2,
      category: 'plumbing',
      desc: 'No water pressure upstairs. I think the pump on the polytank is weak.',
      urgency: 'As soon as possible',
      photos: 3,
      videoSec: 22,
      suggested: 350,
    ),
    () => ArtJob(
      id: 'DJB-24902',
      customer: 'Akua Sarpong',
      area: 'Airport Residential',
      address: '6th Avenue, Airport Residential',
      km: 7.4,
      category: 'plumbing',
      desc: 'Water heater in the master bathroom stopped working. Shower is cold.',
      urgency: 'Today',
      photos: 2,
      voiceSec: 15,
      suggested: 300,
    ),
    () => ArtJob(
      id: 'DJB-24915',
      customer: 'Yaw Ofori',
      area: 'Spintex',
      address: 'Community 18, Spintex Road',
      km: 8.9,
      category: 'plumbing',
      desc: 'Bathroom drain is blocked and smells. Water takes forever to go down.',
      urgency: 'Flexible',
      photos: 1,
      videoSec: 11,
      suggested: 200,
    ),
  ];

  /// Open job posts from customers near you (max 3 shown).
  final List<ArtJob> feed = [];

  WorkStore({this.api}) {
    _refill(1500);
  }

  /// When set and signed in as an active artisan, the feed shows real requests.
  final DjobsApi? api;
  Timer? _poll;

  /// Real requests are flowing (signed in, verified, online on the server).
  bool live = false;
  String? liveError;

  Future<bool> get _signedIn async => api != null && await api!.c.signedIn;

  StreamSubscription<LiveEvent>? _liveEvents;

  /// A new request or a change to one of ours: look now, not at the next poll.
  void listen(Stream<LiveEvent> events) {
    _liveEvents?.cancel();
    _liveEvents = events.listen((_) {
      if (live && online) _pull();
    });
  }

  /// Signed in to the server: only real requests are ever shown, never demo ones.
  bool real = false;

  /// Why the server may not know where we are (GPS off, blocked…).
  String? locationError;
  int _ticks = 0;

  /// Tells the server we're online (with where we are) and starts fetching real requests.
  Future<void> _goLive(bool on) async {
    if (!await _signedIn) return;
    real = true;
    feed.removeWhere((j) => j.serverId == null);
    _poll?.cancel();
    notifyListeners();
    if (on) {
      _ticks = 0;
      _poll = Timer.periodic(const Duration(seconds: 8), (_) async {
        // Every 2 minutes (or while something is wrong) say again where we are.
        _ticks++;
        if (_ticks % 15 == 0 || (!live && _ticks % 3 == 0))
          await _presence(true);
        await _pull();
      });
    }
    await _presence(on);
    if (on) await _pull();
  }

  /// Sends the online switch with our position. Never sends a made-up place.
  Future<void> _presence(bool on) async {
    LatLng? at;
    if (on) {
      try {
        at = await locateOnline();
        locationError = null;
      } catch (e) {
        locationError = e is String
            ? e
            : 'We can’t find your location. Turn on GPS, then try again.';
      }
      if (online != on) return; // switched off while we waited for GPS
    }
    try {
      await api!.setPresence(
        on,
        location: at == null ? null : {'lat': at.latitude, 'lng': at.longitude},
      );
      live = on;
      liveError = null;
    } on ApiException catch (e) {
      live = false;
      liveError = e.offline
          ? 'No connection. You won’t get new jobs until you’re back online.'
          : e.code != null && e.code!.startsWith('FACE_CHECK')
          ? '${e.code}: ${e.message}'
          : e.message;
    }
    notifyListeners();
  }

  /// "Try again" on the jobs screen.
  Future<void> retryLive() => _goLive(true);

  /// Position used for going online.
  Future<LatLng> Function() locateOnline = () async => accra;

  /// Where the artisan is; overridable in tests.
  Future<LatLng> Function() locate = () async => accra;
  Future<LatLng> _here() => locate();

  /// New requests nearby, and whether a sent estimate was accepted.
  Future<void> _pull() async {
    if (!live) return;
    if (!online) return reloadJob();
    try {
      final r = await api!.listArtisanJobs('new');
      final rows = (r['data'] as List? ?? const []).whereType<Json>().toList();
      // Booked jobs (the customer accepted our estimate): never mistake them for "not chosen".
      var act = const <Json>[];
      try {
        act =
            ((await api!.listArtisanJobs('active'))['data'] as List? ??
                    const [])
                .whereType<Json>()
                .toList();
      } on ApiException catch (_) {}
      final booked = {for (final d in act) '${d['id']}'};
      // Requests we already priced live under "sent": keep them on screen (also after a restart).
      try {
        final sent =
            ((await api!.listArtisanJobs('sent'))['data'] as List? ?? const [])
                .whereType<Json>();
        for (final d in sent) {
          if (d['status'] != 'open' ||
              feed.any((j) => j.serverId == d['id']) ||
              job?.serverId == d['id'])
            continue;
          feed.add(_fromServer(d));
        }
        final open = {
          for (final d in sent)
            if (d['status'] == 'open') '${d['id']}',
        };
        final gone = feed
            .where(
              (j) =>
                  j.serverId != null &&
                  j.status == ArtStatus.bidSent &&
                  !open.contains(j.serverId) &&
                  !booked.contains(j.serverId) &&
                  job?.serverId != j.serverId,
            )
            .toList();
        for (final j in gone) {
          feed.remove(j);
          _notify(
            'Estimate not chosen',
            'The customer chose another artisan for ${j.serverRef}, or cancelled the request.',
          );
        }
      } on ApiException catch (_) {}
      final ids = {for (final j in rows) j['id'].toString()};
      // drop requests that are no longer open (taken, cancelled), unless we bid on them
      feed.removeWhere(
        (j) =>
            j.serverId != null &&
            !ids.contains(j.serverId) &&
            j.status == ArtStatus.request,
      );
      for (final d in rows) {
        if (feed.any((j) => j.serverId == d['id'])) continue;
        final j = _fromServer(d);
        feed.insert(0, j);
        _notify(
          'New ${categoryById(j.category).name.toLowerCase()} job in ${j.area}',
          '${j.serverRef} · ${j.kmLabel} away. Send your estimate.',
        );
      }
      // the booked job: may we still cancel? did the customer cancel?
      final mine = job;
      if (mine?.serverId != null && mine!.active) {
        final d = act.where((x) => x['id'] == mine.serverId).firstOrNull;
        if (d == null) {
          if (mine.status != ArtStatus.completed) {
            mine.status = ArtStatus.cancelled;
            _notify(
              'Job cancelled',
              '${mine.serverRef}: the customer or D-JOBS cancelled it.',
            );
          }
        } else {
          mine.canCancel =
              d['can_cancel'] == true ||
              (d['can'] is Map && (d['can'] as Map)['cancel'] == true);
          _sync(mine, d);
        }
      }
      // an estimate we sent that the customer accepted shows up as active
      // (also after a restart, or when the job was booked while the app was closed)
      final cur = job;
      if (act.isNotEmpty &&
          (cur == null || !cur.active || cur.serverId == null)) {
        final d = act.first;
        final had = feed.where((x) => x.serverId == '${d['id']}').firstOrNull;
        final j = _fromServer(d)..status = ArtStatus.accepted;
        _sync(j, d);
        if (cur != null && !cur.active) done.insert(0, cur);
        job = j;
        feed.removeWhere((x) => x.serverId == j.serverId);
        if (had != null)
          _notify(
            'You got the job',
            '${j.serverRef}: the customer chose you and paid into escrow.',
          );
      }
      notifyListeners();
    } on ApiException catch (e) {
      liveError = e.message;
      notifyListeners();
    }
  }

  ArtJob _fromServer(Json d) {
    final customer = d['customer'] is Map
        ? Map<String, dynamic>.from(d['customer'] as Map)
        : const <String, dynamic>{};
    // Artisans don't see the customer's picture (privacy): customer_photo_url is ignored.
    const String? customerPhoto = null;
    final mine = d['my_estimate'] as Json?;
    final media = (d['media'] as List? ?? const []).whereType<Json>();
    final j =
        ArtJob(
            id: '${d['ref'] ?? d['id']}',
            customerPhoto: customerPhoto ?? '',
            customer:
                d['customer'] is Map &&
                    '${(d['customer'] as Map)['name'] ?? ''}'.trim().isNotEmpty
                ? '${(d['customer'] as Map)['name']}'.trim()
                : 'Customer',
            area: '${d['area'] ?? ''}',
            address: '${d['address'] ?? d['area'] ?? ''}',
            km: (((d['distance_m'] as num?) ?? 0) / 100).round() / 10,
            category: '${d['category'] ?? 'handyman'}',
            desc: '${d['description'] ?? ''}',
            urgency: switch (d['urgency']) {
              'now' => 'As soon as possible',
              'today' => 'Today',
              _ => 'This week',
            },
            suggested: (((d['budget'] as num?) ?? 0) / 100).round(),
            photos: media.where((m) => m['kind'] == 'photo').length,
            videoSec:
                media
                    .where((m) => m['kind'] == 'video')
                    .map((m) => (m['duration_seconds'] as num?)?.toInt() ?? 0)
                    .firstOrNull ??
                0,
            voiceSec:
                media
                    .where((m) => m['kind'] == 'voice')
                    .map((m) => (m['duration_seconds'] as num?)?.toInt() ?? 0)
                    .firstOrNull ??
                0,
          )
          ..media = [...media]
          ..mediaAt = DateTime.now()
          ..postedAt = DateTime.tryParse('${d['created_at'] ?? ''}')
          ..at = d['location'] is Map && (d['location'] as Map)['lat'] is num
              ? LatLng(
                  ((d['location'] as Map)['lat'] as num).toDouble(),
                  ((d['location'] as Map)['lng'] as num).toDouble(),
                )
              : null
          ..serverId = '${d['id']}'
          ..serverRef = '${d['ref'] ?? ''}';
    if (mine != null) {
      j
        ..estimate = (((mine['amount'] as num?) ?? 0) / 100).round()
        ..finalFee = j.estimate
        ..status = ArtStatus.bidSent;
    }
    return j;
  }

  /// The server's view of the booked job: its stage (stages can go back), pin and undo window.
  void _sync(ArtJob j, Json d) {
    if (d.containsKey('undo'))
      j.undo = d['undo'] is Map
          ? Map<String, dynamic>.from(d['undo'] as Map)
          : null;
    final m = freshMedia(j.media, j.mediaAt, d['media']);
    if (m != null) {
      j
        ..media = m
        ..mediaAt = DateTime.now();
    }
    if (d.containsKey('location')) {
      final l = d['location'];
      j.at = l is Map && l['lat'] is num && l['lng'] is num
          ? LatLng((l['lat'] as num).toDouble(), (l['lng'] as num).toDouble())
          : null;
    }
    final s = switch (d['status']) {
      'accepted' => ArtStatus.accepted,
      'on_way' => ArtStatus.onWay,
      'arrived' => ArtStatus.arrived,
      'revision' => ArtStatus.revision,
      'in_progress' => ArtStatus.inProgress,
      'completed' => ArtStatus.completed,
      'rated' => ArtStatus.rated,
      'cancelled' => ArtStatus.cancelled,
      _ => null,
    };
    if (s != null) j.status = s;
  }

  /// Reload the booked job from the server (GET /jobs/{job}).
  Future<void> reloadJob() async {
    final j = job, a = api;
    if (j?.serverId == null || a == null) return;
    try {
      final d = ((await a.getJob(j!.serverId!))['data'] as Json?) ?? const {};
      _sync(j, d);
      notifyListeners();
    } on ApiException catch (_) {}
  }

  /// Undo the last step (POST /jobs/{job}/undo). Null when done, or why not.
  Future<String?> undoStage() async {
    final j = job, a = api, u = job?.undo;
    if (j?.serverId == null || a == null || u == null) return null;
    try {
      final r = await a.undoStage(j!.serverId!, '${u['stage']}');
      final d = r['data'];
      if (d is Json && d['status'] != null) {
        _sync(j, d);
        notifyListeners();
      } else {
        j.undo = null;
        await reloadJob();
      }
      return null;
    } on ApiException catch (e) {
      j!.undo = null;
      await reloadJob();
      return e.status == 409
          ? 'Too late to undo: the job has already moved on.'
          : e.message;
    }
  }

  /// Fresh media links for a job (they last 30 minutes): GET /jobs/{job}.
  Future<void> refreshMedia(ArtJob j) async {
    final id = j.serverId;
    if (api == null || id == null) return;
    try {
      final d = ((await api!.getJob(id))['data'] as Json?) ?? const {};
      final media = (d['media'] as List? ?? const [])
          .whereType<Json>()
          .toList();
      if (media.isEmpty && j.media.isEmpty) return;
      j
        ..media = media
        ..mediaAt = DateTime.now();
      notifyListeners();
    } on ApiException catch (_) {}
  }

  // ───── helpers ─────
  void _notify(String t, String b) {
    final n = Notice(t, b);
    inbox.insert(0, n);
    notice.value = n;
  }

  void _after(int ms, VoidCallback f) {
    _timers.add(
      Timer(Duration(milliseconds: ms), () {
        f();
        notifyListeners();
      }),
    );
  }

  void _clear() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  /// SIM: keep up to 3 open posts in the feed.
  void _refill(int ms) {
    _after(ms, () async {
      if (!online || live || real) return;
      // Signed in: only real requests, never sample ones (also while under review).
      if (await _signedIn) return clearDemo();
      var added = 0;
      while (feed.length < 3) {
        feed.add(_requests[_reqIndex % _requests.length]());
        _reqIndex++;
        added++;
      }
      if (added == 0) return;
      final n = feed.last;
      _notify(
        added > 1
            ? '$added new jobs near you'
            : 'New ${categoryById(n.category).name.toLowerCase()} job in ${n.area}',
        added > 1
            ? 'Customers in your areas need a plumber. Send your estimates.'
            : 'Respond before it expires · ${n.km} km away',
      );
    });
  }

  /// Pull to refresh: fetch the latest requests now.
  Future<void> refresh() async {
    if (live && online) await _pull();
    await reloadJob();
  }

  /// Signed in: drop the sample job posts and never add more.
  void clearDemo() {
    real = true;
    final before = feed.length;
    feed.removeWhere((j) => j.serverId == null);
    if (feed.length != before) notifyListeners();
  }

  // ───── availability & job posts ─────
  void setOnline(bool v) {
    online = v;
    _goLive(v);
    if (v) _refill(1200);
    notifyListeners();
  }

  void skip(ArtJob j) {
    feed.remove(j);
    notifyListeners();
    _refill(6000);
  }

  /// Sends an estimate. For a real job this waits for the server; null when sent, or why not.
  Future<String?> sendEstimate(ArtJob j, int amount, String note) async {
    if (j.serverId != null) return _sendReal(j, amount, note);
    j.estimate = amount;
    j.finalFee = amount;
    j.note = note.trim().isEmpty ? null : note.trim();
    j.status = ArtStatus.bidSent;
    notifyListeners();
    // SIM: the customer compares estimates. You win if you're free; otherwise they pick someone else.
    _after(5000, () {
      if (j.status != ArtStatus.bidSent || !feed.contains(j)) return;
      if (job == null) {
        j.status = ArtStatus.accepted;
        job = j;
        feed.remove(j);
        _notify(
          'You got the job',
          '${j.customer} chose you · ${j.address}. ₵${j.estimate + serviceFeeOn(j.estimate)} is held in escrow.',
        );
      } else {
        feed.remove(j);
        _notify(
          'Estimate not chosen',
          '${j.customerCap} picked another artisan this time.',
        );
        _refill(3000);
      }
    });
    return null;
  }

  Future<String?> _sendReal(ArtJob j, int amount, String note) async {
    try {
      await api!.sendEstimate(
        j.serverId!,
        amount * 100,
        note: note.trim().isEmpty ? null : note.trim(),
      );
      j
        ..estimate = amount
        ..finalFee = amount
        ..note = note.trim().isEmpty ? null : note.trim()
        ..status = ArtStatus.bidSent;
      _notify(
        'Estimate sent',
        '₵$amount for ${j.serverRef}. The customer is comparing estimates now.',
      );
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      notifyListeners();
      return e.offline
          ? 'No connection. Check your data and try again.'
          : e.message;
    }
  }

  /// Changes a sent estimate (only until the customer books, or while they approve a payment).
  Future<String?> changeEstimate(ArtJob j, int amount, String note) async {
    if (j.serverId == null) {
      j
        ..estimate = amount
        ..finalFee = amount
        ..note = note.trim().isEmpty ? null : note.trim();
      notifyListeners();
      return null;
    }
    try {
      await api!.updateMyEstimate(
        j.serverId!,
        amount * 100,
        note: note.trim().isEmpty ? null : note.trim(),
      );
      j
        ..estimate = amount
        ..finalFee = amount
        ..note = note.trim().isEmpty ? null : note.trim();
      _notify(
        'Estimate changed',
        '₵$amount for ${j.serverRef}. The customer has been told.',
      );
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.offline
          ? 'No connection. Check your data and try again.'
          : e.message;
    }
  }

  /// Takes a sent estimate back: the customer stops seeing it, and the request is "new" again.
  Future<String?> withdrawEstimate(ArtJob j) async {
    if (j.serverId != null) {
      try {
        await api!.withdrawMyEstimate(j.serverId!);
      } on ApiException catch (e) {
        return e.offline
            ? 'No connection. Check your data and try again.'
            : e.message;
      }
    }
    j
      ..status = ArtStatus.request
      ..estimate = 0
      ..note = null;
    notifyListeners();
    return null;
  }

  /// A stage change is on its way to the server: the buttons show "Updating…".
  bool busy = false;

  /// One stage change. A real job moves on only when the server agrees; returns why not, or null.
  Future<String?> _stage(
    Future<Json> Function(DjobsApi a, String id) call,
    void Function(ArtJob j) apply,
  ) async {
    final j = job, a = api;
    if (j == null || busy) return null;
    if (j.serverId == null || a == null) {
      apply(j);
      notifyListeners();
      return null;
    }
    busy = true;
    notifyListeners();
    try {
      final r = await call(a, j.serverId!).timeout(const Duration(seconds: 30));
      apply(j);
      final d = r['data'];
      if (d is Json && d['status'] != null) _sync(j, d);
      busy = false;
      notifyListeners();
      reloadJob(); // the undo window, and the server's exact status
      return null;
    } on ApiException catch (e) {
      busy = false;
      await reloadJob(); // the job may have moved on: show where it really is
      // A refused picture list (422, errors.media[0]) is shown as the server says it.
      return mediaProblem(e) ??
          (e.message.isEmpty
              ? 'Couldn’t update the job. Please try again.'
              : e.message);
    } on TimeoutException {
      busy = false;
      await reloadJob();
      return 'D-JOBS is taking too long to answer. Check your connection and try again.';
    } catch (_) {
      busy = false;
      notifyListeners();
      return 'Couldn’t reach D-JOBS. Check your connection and try again.';
    }
  }

  /// The artisan backs out of a booked job. Null when done, or why not.
  /// [onCount] gets `{in_last_days, count, limit, paused}` from the server.
  Future<String?> cancelAsArtisan(
    String reason, {
    void Function(Json cancels)? onCount,
  }) async {
    final j = job, a = api;
    if (j?.serverId == null || a == null)
      return 'This job can’t be cancelled here.';
    try {
      final r = await a.artisanCancel(j!.serverId!, reason);
      final c =
          (r['cancels'] as Json?) ??
          ((r['data'] as Json?)?['cancels'] as Json?);
      if (c != null) onCount?.call(c);
      j.status = ArtStatus.cancelled;
      if (c?['paused'] == true) setOnline(false);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.status == 409)
        return 'You can’t cancel after arriving. Call D-JOBS support to stop this job.';
      return e.message;
    }
  }

  // ───── travel ─────
  Future<String?> setOff({Ride? ride}) =>
      _stage((a, id) => a.startTravel(id, ride: ride != null), (j) {
        j.ride = ride;
        if (ride != null)
          balance -= ride.fare; // fare charged to the artisan's wallet
        j.status = ArtStatus.onWay;
      });

  /// The server accepts arrival only within 300 m of the customer's pin.
  Future<String?> arrived() async {
    if (job?.serverId == null || busy)
      return _stage(
        (a, id) async => const {},
        (j) => j.status = ArtStatus.arrived,
      );
    busy = true;
    notifyListeners();
    LatLng here;
    try {
      here = await _here().timeout(const Duration(seconds: 25));
    } catch (_) {
      busy = false;
      notifyListeners();
      return 'Couldn’t get your location. Turn on location (precise) and try again.';
    }
    busy = false;
    return _stage(
      (a, id) => a.markArrived(id, here.latitude, here.longitude),
      (j) => j.status = ArtStatus.arrived,
    );
  }

  // ───── fee ─────
  Future<String?> confirmFeeAndStart() =>
      _stage((a, id) => a.startJob(id), (j) => j.status = ArtStatus.inProgress);

  Future<String?> proposeFee(int fee, String reason) async {
    final j = job!;
    if (j.serverId != null) {
      // The customer approves on their phone; the server's status tells us.
      return _stage((a, id) => a.reviseFee(id, fee * 100, reason), (j) {
        j.revision = FeeRevision(fee, reason);
        j.status = ArtStatus.revision;
      });
    }
    j.revision = FeeRevision(fee, reason);
    j.status = ArtStatus.revision;
    notifyListeners();
    // SIM: customer reviews the update.
    _after(4500, () {
      if (job != j || j.status != ArtStatus.revision) return;
      if (simCustomerDeclinesFee) {
        _cancelByCustomer(j, 'declined the fee update');
        return;
      }
      j.finalFee = j.revision!.fee;
      j.revision = null;
      j.status = ArtStatus.inProgress;
      _notify(
        'Fee approved',
        '${j.customerCap} approved ₵${j.finalFee}. You can start work.',
      );
    });
    return null;
  }

  void _cancelByCustomer(ArtJob j, String why) {
    final transport = (j.ride?.fare ?? calloutDefaultTransport).toDouble();
    final inconv = j.status == ArtStatus.onWay
        ? 0.0
        : calloutInconvenience.toDouble();
    j.callout = Callout(transport, inconv);
    j.status = ArtStatus.cancelled;
    final p = payoutFor(j);
    balance += p.net;
    payouts.insert(0, p);
    _notify(
      'Cancelled on site',
      '${j.customerCap} $why · call-out ${cedi(j.callout!.total)} added',
    );
  }

  /// SIM: customer cancels (demo panel).
  void simCustomerCancels() {
    final j = job;
    if (j == null ||
        !const [
          ArtStatus.onWay,
          ArtStatus.arrived,
          ArtStatus.revision,
        ].contains(j.status))
      return;
    _cancelByCustomer(j, 'cancelled the job');
    notifyListeners();
  }

  // ───── materials (MP-01 … MP-12) ─────
  /// Materials for a job come from one shop. False if the cart holds another's.
  bool fitsCart(String id) =>
      cart.isEmpty || productById(cart.keys.first).shop == productById(id).shop;

  void addToCart(String id) {
    if (!fitsCart(id)) cart.clear();
    cart[id] = (cart[id] ?? 0) + 1;
    notifyListeners();
  }

  void removeFromCart(String id) {
    final q = (cart[id] ?? 0) - 1;
    if (q <= 0) {
      cart.remove(id);
    } else {
      cart[id] = q;
    }
    notifyListeners();
  }

  double get cartTotal => r2(
    cart.entries.fold<double>(
          0,
          (s, e) => s + productById(e.key).price * e.value,
        ) *
        (plans.contains(ArtisanPlan.marketPro) ? .95 : 1),
  );

  bool get canSendMaterials =>
      job?.status == ArtStatus.inProgress &&
      (job!.materials == null) &&
      cart.isNotEmpty;

  void sendMaterialsEstimate() {
    final j = job!;
    j.materials = Materials(
      estId: 'EST-${4100 + _rand.nextInt(800)}',
      items: cart.entries.map((e) => MatItem(e.key, e.value)).toList(),
      total: cartTotal,
    );
    cart.clear();
    notifyListeners();
    _after(4500, () {
      final m = j.materials;
      if (m == null || m.status != MatStatus.estimate) return;
      m.status = MatStatus.approved;
      _notify(
        'Materials approved',
        '${j.customerCap} approved the estimate. You can buy now.',
      );
    });
  }

  Set<String> get materialShops =>
      job?.materials?.items.map((i) => productById(i.productId).shop).toSet() ??
      {};

  /// MP-04/05: capture purchase. Returns true if blocked by variance.
  bool capturePurchase({
    required String invoice,
    required String code,
    required double till,
  }) {
    final j = job!;
    final m = j.materials!;
    j.invoiceNo = invoice;
    m.codeMatched = materialShops.any(
      (s) => shopCodes[s] == code.trim().toUpperCase(),
    );
    final over = till - m.total;
    if (over > m.total * varPct || over > varAbs) {
      m.revised = till;
      m.status = MatStatus.variance;
      notifyListeners();
      _after(5000, () {
        if (m.status != MatStatus.variance) return;
        m.total = m.revised!;
        m.revised = null;
        m.status = MatStatus.purchased;
        _notify(
          'Price change approved',
          '${j.customerCap} approved the new total. You can complete the purchase.',
        );
      });
      return true;
    }
    m.total = till;
    m.status = MatStatus.purchased;
    notifyListeners();
    return false;
  }

  void recordDelivery() {
    job!.materials!.status = MatStatus.delivered;
    notifyListeners();
  }

  void confirmMaterials() {
    final j = job!;
    final m = j.materials!;
    m.status = MatStatus.confirmed;
    notifyListeners();
    _after(4500, () {
      if (m.status != MatStatus.confirmed) return;
      if (!m.codeMatched) {
        m.status = MatStatus.held;
        m.caseId = 'DJ-${4400 + _rand.nextInt(99)}';
        _notify(
          'Order held',
          'The shop code didn’t validate. Support will contact you. Case ${m.caseId}.',
        );
      } else {
        m.status = MatStatus.paid;
        _notify(
          'Materials paid',
          '${j.customerCap} paid. Materials cost is recovered in your payout.',
        );
      }
    });
  }

  bool get completeBlocked {
    final s = job?.materials?.status;
    return s != null &&
        const [
          MatStatus.estimate,
          MatStatus.approved,
          MatStatus.variance,
          MatStatus.purchased,
          MatStatus.delivered,
        ].contains(s);
  }

  // ───── completion & payout ─────
  /// Mark the work done, with the ids of the "Work done" pictures (none is fine).
  Future<String?> complete({List<String> media = const []}) async {
    final j = job!;
    // Never report "done" for a step that didn't run.
    if (busy) return 'The job is still updating. Try again in a moment.';
    final err = await _stage(
      (a, id) => a.completeJob(id, media: media),

      (j) => j.status = ArtStatus.completed,
    );
    if (err != null || j.serverId != null)
      return err; // the real customer confirms and rates
    _after(5000, () {
      if (j.status != ArtStatus.completed) return;
      j.status = ArtStatus.rated;
      j.rating = 5;
      final p = payoutFor(j);
      balance += p.net;
      payouts.insert(0, p);
      _notify(
        'Paid ${cedi(p.net)}',
        '${j.customerCap} confirmed and rated you ★★★★★. Money is in your wallet.',
      );
    });
    return null;
  }

  /// Close a finished/cancelled job and look for the next request.
  void closeJob() {
    final j = job;
    if (j != null) done.insert(0, j);
    job = null;
    notifyListeners();
    _refill(4000);
  }

  // ───── wallet ─────
  /// Returns null on success or a message if it needs review.
  String? withdraw(double amount) {
    if (amount <= 0 || amount > balance)
      return 'Enter an amount up to ${ghs(balance)}.';
    balance -= amount;
    notifyListeners();
    if (amount > 2000) return 'review';
    return null;
  }

  // ───── tax: nothing per job, settled after each quarter ─────
  bool tinLinked = false;
  PermitState permit = PermitState.none;

  /// First day of this quarter and of the next.
  (DateTime, DateTime) get quarter {
    final n = DateTime.now();
    final m = ((n.month - 1) ~/ 3) * 3 + 1;
    return (DateTime(n.year, m), DateTime(n.year, m + 3));
  }

  double get quarterTurnover => payouts
      .where((p) => !p.at.isBefore(quarter.$1))
      .fold(0, (s, p) => s + p.labour);
  double get mtsDue => r2(quarterTurnover * graRate);
  double get permitDue =>
      permit == PermitState.accepted ? 0 : permitAnnualFee / 4;
  double get taxDue => r2(mtsDue + permitDue);

  void linkTin() {
    tinLinked = true;
    notifyListeners();
  }

  void sendPermit() {
    permit = PermitState.pending;
    notifyListeners();
    _after(6000, () => permit = PermitState.accepted); // SIM: staff accept it
  }

  // ───── plans ─────
  final plans = <ArtisanPlan>{}, ending = <ArtisanPlan>{};

  /// False when the wallet doesn't cover the fee.
  bool startPlan(ArtisanPlan p) {
    if (balance < p.fee) return false;
    balance -= p.fee;
    plans.add(p);
    notifyListeners();
    return true;
  }

  void togglePlanEnding(ArtisanPlan p) {
    ending.contains(p) ? ending.remove(p) : ending.add(p);
    notifyListeners();
  }

  double get earnedToday => payouts
      .where((p) => DateTime.now().difference(p.at).inHours < 24)
      .fold(0, (s, p) => s + p.net);

  // ───── training ─────
  void enrol(Course c) {
    c.progress = .05;
    notifyListeners();
    _after(2500, () => c.progress = .35);
  }

  void setSim({bool? declineFee}) {
    if (declineFee != null) simCustomerDeclinesFee = declineFee;
    notifyListeners();
  }

  void clearNotice() => notice.value = null;

  /// Stop all simulated customer activity (tests / sign-out).
  void stopTimers() => _clear();

  @override
  void dispose() {
    _poll?.cancel();
    _liveEvents?.cancel();
    _clear();
    super.dispose();
  }
}
