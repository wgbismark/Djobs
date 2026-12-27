import 'package:flutter/material.dart';

class ServiceCategory {
  final String id, name, desc;
  final IconData icon;
  const ServiceCategory(this.id, this.name, this.icon, this.desc);
}

class Artisan {
  final String id, name, first, trade, area, avail, regId, bio, eta;
  final double rating;
  final int jobs, years, price;
  final Color tone;
  final String? nvti, bidNote;
  final List<String> skills;
  const Artisan({
    required this.id,
    required this.name,
    required this.first,
    required this.trade,
    required this.rating,
    required this.jobs,
    this.years = 5,
    required this.area,
    this.avail = 'today',
    this.price = 0,
    this.regId = '',
    required this.tone,
    this.nvti,
    this.bidNote,
    this.eta = '',
    this.bio = '',
    this.skills = const [],
  });

  String get initials => name.split(' ').map((s) => s[0]).join();
}

class Customer {
  String name, email, phone;
  Customer({required this.name, required this.email, this.phone = ''});
  String get first => name.split(' ').first;
  String get initials => name.trim().split(RegExp(r'\s+')).take(2).map((s) => s[0].toUpperCase()).join();
}

class Address {
  final String label, line, area, gps;
  final double? lat, lng;
  const Address({required this.label, required this.line, required this.area, this.gps = '', this.lat, this.lng});
}

class Skill {
  final String id, name, cat;
  final List<String> kw;
  final bool pending;
  const Skill(this.id, this.name, this.cat, this.kw, {this.pending = false});
}

class Product {
  final String id, name, shop, cat;
  final int price;
  final IconData icon;
  const Product(this.id, this.name, this.shop, this.price, this.cat, this.icon);
}

class Shop {
  final String id, name, area;
  const Shop(this.id, this.name, this.area);
}

class Ride {
  final String name;
  final int fare;
  final String eta;
  final Color tone;
  const Ride(this.name, this.fare, this.eta, this.tone);
}

class Bid {
  final String artisanId;
  final int estimate;
  final String? note;
  final String eta;

  /// From the server's estimate: the 5% service fee and what the customer pays (cedis).
  final double? serviceFee, total;
  const Bid(this.artisanId, this.estimate, this.note, this.eta, {this.serviceFee, this.total});
}

enum JobStatus { open, accepted, onWay, arrived, revision, inProgress, completed, rated, cancelled }

enum MatStatus { estimate, approved, variance, purchased, delivered, confirmed, paid, held }

class MatItem {
  final String productId;
  final int qty;
  const MatItem(this.productId, this.qty);
}

class Materials {
  final String estId;
  final List<MatItem> items;
  double total;
  double? revised;
  MatStatus status;
  bool codeMatched;
  String? caseId;
  Materials({required this.estId, required this.items, required this.total, this.status = MatStatus.estimate, this.codeMatched = true});
}

class FeeRevision {
  final int fee;
  final String reason;
  const FeeRevision(this.fee, this.reason);
}

class Callout {
  final double transport, inconvenience;
  const Callout(this.transport, this.inconvenience);
  double get total => transport + inconvenience;
}

class Job {
  final String id;
  final String category;
  final String desc;
  final String urgency;
  final int photos, voiceSec, videoSec;
  final List<String> skills;
  final List<String> matched;
  final DateTime postedAt;
  JobStatus status;
  final List<Bid> bids = [];
  String? artisanId;

  /// The job's exact pin, as sent to the server (CustomerJob.location).
  double? lat, lng;

  /// Where the booked artisan is now (CustomerJob.artisan_location), while on the way.
  double? artisanLat, artisanLng;

  /// The same request on the D-JOBS server (when signed in): its id, reference,
  /// how many real estimates it has, or why sending it failed.
  String? serverId, serverRef, serverError;
  int serverEstimates = 0;
  bool sending = false;

  /// Made while signed in: only real estimates are shown, never demo ones.
  bool real = false;

  /// Photos, video and voice note being uploaded before the request goes out.
  int uploadDone = 0, uploadTotal = 0;

  /// The job's pictures from the server, each with its stage (Before, Work done,
  /// After), and when their 30-minute links were fetched.
  List<Map<String, dynamic>> media = [];
  DateTime? mediaAt;

  /// A complaint is open on the job (status "disputed"): the customer can still add photos.
  bool disputed = false;


  /// Who cancelled (customer, artisan or staff), and the request this one replaced.
  String? cancelledBy, repostedFrom;
  int estimate = 0, finalFee = 0;
  double fee = 0;
  double paid = 0;
  String network = '';
  Ride? ride;
  FeeRevision? revision;
  Materials? materials;
  Callout? callout;
  double? refund;
  int? rating;

  Job({
    required this.id,
    required this.category,
    required this.desc,
    required this.urgency,
    this.photos = 0,
    this.voiceSec = 0,
    this.videoSec = 0,
    this.skills = const [],
    this.matched = const [],
    required this.postedAt,
    this.status = JobStatus.open,
  });

  bool get isLive => status != JobStatus.rated && status != JobStatus.cancelled;
}
