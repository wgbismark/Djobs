import 'dart:math';

/// The reference check (GET /artisans/me/reference, and the `reference` block of
/// GET /artisans/me). After [afterJobs] completed jobs the artisan gets no new jobs
/// until their partner manager has checked a reference person. The app only shows
/// where it stands: the partner manager does the check in the partner portal.
class ArtisanReference {
  const ArtisanReference({
    required this.required,
    required this.afterJobs,
    required this.jobsDone,
    this.name,
    this.phoneVerified = false,
    this.checked = false,
    this.entered = false,
  });

  /// True once [afterJobs] jobs are done and the reference isn't confirmed and checked:
  /// no new requests, and estimates or accepting a hire answer 409.
  final bool required;
  final int afterJobs, jobsDone;

  /// What the partner manager entered (null before they did).
  final bool entered;
  final String? name;
  final bool phoneVerified, checked;

  /// after_jobs 0: the rule is off, nothing is shown.
  bool get ruleOn => afterJobs > 0;

  /// The progress card: from day one until the partner manager has checked it.
  bool get showProgress => ruleOn && !checked;

  /// Jobs left before the reference is needed.
  int get left => max(0, afterJobs - jobsDone);

  static ArtisanReference? parse(Object? raw) {
    if (raw is! Map) return null;
    final r = raw['data'] is Map && !raw.containsKey('after_jobs') ? raw['data'] as Map : raw;
    final person = r['reference'];
    int n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    return ArtisanReference(
      required: r['required'] == true,
      afterJobs: n(r['after_jobs']),
      jobsDone: n(r['jobs_done']),
      entered: person is Map,
      name: person is Map ? ('${person['name'] ?? person['full_name'] ?? ''}'.trim().isEmpty ? null : '${person['name'] ?? person['full_name']}'.trim()) : null,
      phoneVerified: person is Map && person['phone_verified'] == true,
      checked: person is Map && person['checked_by_partner_manager'] == true,
    );
  }
}
