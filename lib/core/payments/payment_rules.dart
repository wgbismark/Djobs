/// Payment rules from the API (v1.0.3), shared by the screens and the stores.
library;

/// The statuses a payment can end in.
const _final = {'succeeded', 'failed', 'expired', 'cancelled', 'reversed'};

bool paymentFinal(Map<String, dynamic> p) => _final.contains('${p['status']}');

/// Paid and usable (not "paid too late, being returned").
bool paymentOk(Map<String, dynamic> p) => p['status'] == 'succeeded' && p['returned'] != true;

/// How long to wait before checking again: every 3 s for the first minute, then every 12 s.
/// There is no time limit: only the status decides.
Duration paymentPollGap(Duration elapsed) => elapsed < const Duration(minutes: 1) ? const Duration(seconds: 3) : const Duration(seconds: 12);
