/// Whether this phone's D-JOBS is out of date.
enum UpdateDecision { none, soft, forced }

/// "1.0.31", "1.0.31+33" or "v1.0.31" → [1, 0, 31]. Anything else → null.
List<int>? parseVersion(String? s) {
  if (s == null) return null;
  final core = s
      .trim()
      .replaceFirst(RegExp('^[vV]'), '')
      .split('+')
      .first
      .split('-')
      .first;
  final parts = core.split('.');
  if (parts.isEmpty || parts.length > 3) return null;
  final out = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    out.add(n);
  }
  while (out.length < 3) {
    out.add(0);
  }
  return out;
}

/// Numeric, part by part (so 1.0.9 < 1.0.31). Null when either can't be read.
int? compareVersions(String? a, String? b) {
  final x = parseVersion(a), y = parseVersion(b);
  if (x == null || y == null) return null;
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

/// Below [min] → forced; below [latest] → soft; otherwise (or unreadable) → none.
/// "0.0.0" (the defaults) never prompts, so a failed fetch never blocks anyone.
UpdateDecision decideUpdate({
  required String? installed,
  required String? latest,
  required String? min,
}) {
  if (parseVersion(installed) == null) return UpdateDecision.none;
  final belowMin = compareVersions(installed, min);
  if (belowMin != null && belowMin < 0) return UpdateDecision.forced;
  final belowLatest = compareVersions(installed, latest);
  if (belowLatest != null && belowLatest < 0) return UpdateDecision.soft;
  return UpdateDecision.none;
}
