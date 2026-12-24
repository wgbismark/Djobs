import 'package:intl/intl.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';

/// Money rules — placeholders, must become server config (spec §7.1).
/// The customer's service fee: 5% on top of the job price. Real estimates carry the server's
/// service_fee and total; this is only for demo jobs.
const serviceRate = 0.05;
double serviceFeeOn(num price) => r2(price * serviceRate);
const commissionRate = 0.10;
const graRate = 0.03;
const calloutInconvenience = 25;
const calloutDefaultTransport = 30;
const matFeeRate = 0.05;

double r2(num n) => (n * 100).round() / 100;
double matFee(num base) => r2(base * matFeeRate);
double matDue(Materials m) => r2(m.total + matFee(m.total));

final _ghs = NumberFormat('#,##0.00', 'en_US');
String ghs(num n) => 'GHS ${_ghs.format(n)}';
String cedi(num n) => '₵${n % 1 == 0 ? n.toInt() : n.toStringAsFixed(2)}';

Callout calloutFor(Job j) {
  if (j.status == JobStatus.accepted) return const Callout(0, 0);
  final transport = (j.ride?.fare ?? calloutDefaultTransport).toDouble();
  final inconv = j.status == JobStatus.onWay ? 0.0 : calloutInconvenience.toDouble();
  return Callout(transport, inconv);
}

class Stage {
  final JobStatus id;
  final String title;
  const Stage(this.id, this.title);
}

const stages = [
  Stage(JobStatus.open, 'Estimate chosen'),
  Stage(JobStatus.accepted, 'Your artisan is confirmed'),
  Stage(JobStatus.onWay, 'On the way'),
  Stage(JobStatus.arrived, 'Arrived · inspecting the job'),
  Stage(JobStatus.inProgress, 'Work in progress'),
  Stage(JobStatus.completed, 'Marked complete'),
];

int stageIndex(JobStatus s) {
  if (s == JobStatus.rated) return stages.length;
  if (s == JobStatus.revision) return 3;
  return stages.indexWhere((x) => x.id == s);
}

String statusTitle(Job j) {
  switch (j.status) {
    case JobStatus.open:
      final n = j.bids.length;
      return n == 0 ? 'Collecting estimates' : '$n estimate${n > 1 ? 's' : ''} received';
    case JobStatus.accepted:
      return 'Artisan confirmed';
    case JobStatus.onWay:
      return 'On the way';
    case JobStatus.arrived:
      return 'Arrived · inspecting';
    case JobStatus.revision:
      return 'Fee update to approve';
    case JobStatus.inProgress:
      return 'Work in progress';
    case JobStatus.completed:
      return 'Marked complete';
    case JobStatus.rated:
      return 'Completed';
    case JobStatus.cancelled:
      return 'Cancelled';
  }
}

/// Keyword matcher standing in for POST /v1/match/suggest (spec §6.2).
class MatchResult {
  final List<Skill> skills;
  final List<({Artisan artisan, List<String> overlap})> pros;
  final String? cat;
  const MatchResult(this.skills, this.pros, this.cat);
  static const empty = MatchResult([], [], null);
}

MatchResult matchJob(String text) {
  final t = ' ${text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')} ';
  if (t.trim().length < 3) return MatchResult.empty;
  final scored = <({Skill s, int score})>[];
  for (final k in skillDb) {
    final hits = k.kw.where((w) => t.contains(' $w') || t.contains('$w ')).length;
    final score = hits + (t.contains(k.name.toLowerCase()) ? 2 : 0);
    if (score > 0) scored.add((s: k, score: score));
  }
  scored.sort((a, b) => b.score.compareTo(a.score));
  final top = scored.take(3).map((e) => e.s).toList();
  final topIds = top.map((s) => s.id).toList();
  final pros = <({Artisan artisan, List<String> overlap, double fit})>[];
  for (final a in artisans) {
    final overlap = topIds.where(a.skills.contains).toList();
    if (overlap.isEmpty) continue;
    final fit = overlap.fold<double>(0, (acc, id) => acc + (3 - topIds.indexOf(id))) + a.rating;
    pros.add((artisan: a, overlap: overlap, fit: fit));
  }
  pros.sort((a, b) => b.fit.compareTo(a.fit));
  return MatchResult(top, pros.take(4).map((p) => (artisan: p.artisan, overlap: p.overlap)).toList(), top.isEmpty ? null : top.first.cat);
}

/// Skill names the server gave (registration-options), by code.
final serverSkillNames = <String, String>{};

String skillName(String id) =>
    serverSkillNames[id] ??
    skillDb.firstWhere((s) => s.id == id, orElse: () => Skill(id, id, '', const [])).name;

/// Monthly plan fees in cedis, as GET /public/pricing gave them on 11 Dec 2026.
const planArtisanPro = 100;
const planMarketPro = 60;
const planShopStarter = 120;
const planShopPro = 250;

/// Assembly permit for the year. PLACEHOLDER: each assembly sets its own.
const permitAnnualFee = 120.0;

/// Shop registry codes printed on invoices (API format DJ-SHP-00014). Demo values.
const shopCodes = {'aop': 'DJ-SHP-00014', 'mbm': 'DJ-SHP-00021', 'spe': 'DJ-SHP-00027', 'ocs': 'DJ-SHP-00033'};
