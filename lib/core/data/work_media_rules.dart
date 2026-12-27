import 'dart:math';

import 'package:djobs/core/api/api_client.dart';

// ───── Photos and video of the finished work: the API's rules ─────
// Upload each file first (POST /jobs/media), then send the ids with the action:
// POST /jobs/{job}/complete, /confirm or /after-media.

typedef WorkMediaList = List<Map<String, dynamic>>;

/// Per person, per job: up to 5 photos and 1 video (60 s). No voice notes.
const workMaxPhotos = 5, workMaxVideos = 1, workMaxVideoSeconds = 60;
const workPhotoBytes = 5 * 1024 * 1024, workVideoBytes = 25 * 1024 * 1024;
const workPhotoTypes = {'jpg', 'jpeg', 'png'};
const workVideoTypes = {'mp4', 'mov', '3gp', 'webm'};

/// Where a picture of the job comes from (JobMedia.stage).
enum MediaStage { before, workDone, after }

/// request → Before, work_done → Work done, customer_after → After.
MediaStage stageOf(Map<String, dynamic> m) => switch ('${m['stage'] ?? ''}') {
  'work_done' => MediaStage.workDone,
  'customer_after' => MediaStage.after,
  _ => MediaStage.before,
};

WorkMediaList mediaOf(WorkMediaList all, MediaStage s) => [
  for (final m in all)
    if (stageOf(m) == s) m,
];

/// How many more photos and videos this person may still add to the job.
({int photos, int videos}) workRoom(WorkMediaList sent) => (
  photos: max(
    0,
    workMaxPhotos - sent.where((m) => m['kind'] == 'photo').length,
  ),
  videos: max(
    0,
    workMaxVideos - sent.where((m) => m['kind'] == 'video').length,
  ),
);

/// The server's message about the pictures (422, errors.media[0]), shown as it is.
String? mediaProblem(ApiException e) =>
    e.fields['media']?.firstOrNull ??
    e.fields.entries
        .where((f) => f.key.startsWith('media'))
        .expand((f) => f.value)
        .firstOrNull;

/// "Some photos or videos were not found. Add them again.": the uploads expired.
bool mediaMissing(String? message) =>
    message != null && message.toLowerCase().contains('not found');

/// The job's media from a fresh GET /jobs/{job}, or null to keep what's on screen:
/// the same pictures keep their links for 25 minutes, so they don't reload on every poll.
WorkMediaList? freshMedia(WorkMediaList shown, DateTime? shownAt, Object? raw) {
  if (raw is! List) return null;
  final next = [
    for (final m in raw)
      if (m is Map) Map<String, dynamic>.from(m),
  ];
  var same = next.length == shown.length;
  for (var i = 0; same && i < next.length; i++) {
    same =
        '${next[i]['id']}' == '${shown[i]['id']}' &&
        next[i]['stage'] == shown[i]['stage'];
  }
  final stale =
      shownAt == null ||
      DateTime.now().difference(shownAt) > const Duration(minutes: 25);
  return same && !stale ? null : next;
}
