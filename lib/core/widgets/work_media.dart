import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:video_player/video_player.dart';

import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/job_media.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';
import 'package:djobs/core/data/work_media_rules.dart';

export 'package:djobs/core/data/work_media_rules.dart';
import 'package:djobs/customer/screens/request/attachments.dart'
    show DraftMedia;

/// Pictures picked but not sent yet, kept per job while the app is open, so leaving the
/// screen (or a failed send) never loses them.
class WorkDrafts {
  static final _all = <String, List<DraftMedia>>{};
  static List<DraftMedia> of(String key) => [...?_all[key]];
  static void keep(String key, List<DraftMedia> m) =>
      m.isEmpty ? _all.remove(key) : _all[key] = [...m];
  static void clear(String key) => _all.remove(key);
}

/// The person stopped the upload.
class UploadStopped implements Exception {
  const UploadStopped();
}

/// Sends every picture not sent yet. Each one keeps its id, so trying again never
/// sends it twice. Returns all the ids, in order.
Future<List<String>> uploadWorkMedia(
  List<DraftMedia> drafts, {
  required Future<String> Function(DraftMedia m) send,
  void Function(int done, int total)? onProgress,
  bool Function()? stop,
}) async {
  final total = drafts.length;
  var done = drafts.where((d) => d.uploadedId != null).length;
  onProgress?.call(done, total);
  for (final d in drafts) {
    if (d.uploadedId != null) continue;
    if (stop?.call() ?? false) throw const UploadStopped();
    d.uploadedId = await send(d);
    onProgress?.call(++done, total);
  }
  return [for (final d in drafts) d.uploadedId!];
}

/// POST /jobs/media for one picture; returns media.id.
Future<String> Function(DraftMedia m) apiSender(DjobsApi api) => (m) async {
  final bytes = await File(m.path).readAsBytes();
  final r = await api
      .uploadJobMedia(
        m.kind,
        ApiFile('file', m.name, bytes),
        seconds: m.kind == 'video' ? m.seconds : null,
      )
      .timeout(const Duration(minutes: 3));
  final d = (r['media'] as Map?) ?? (r['data'] as Map?) ?? r;
  final id = '${d['id'] ?? ''}';
  if (id.isEmpty) throw StateError('no id');
  return id;
};

/// Why an upload failed, in words the person can act on.
String uploadProblem(Object e) => switch (e) {
  ApiException(offline: true) =>
    'No connection. Your pictures are kept here: try again when you have data.',
  ApiException(status: 413) => 'That file is too big to send. Photos can be up to 5 MB and a video up to 25 MB.',
  ApiException e =>
    mediaProblem(e) ??
        e.fields.values.expand((v) => v).firstOrNull ??
        e.message,
  FileSystemException _ =>
    'A picture is no longer on this phone. Remove it and add it again.',
  TimeoutException _ => 'Sending is taking too long. Check your connection and try again: what was sent is kept.',
  _ => 'Couldn’t send the pictures. Check your connection and try again.',
};

String _ext(String path) {
  final i = path.lastIndexOf('.');
  return i < 0 ? '' : path.substring(i + 1).toLowerCase();
}

String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Up to [photoRoom] photos and [videoRoom] video, camera first, gallery allowed.
class WorkMediaPicker extends StatefulWidget {
  const WorkMediaPicker({
    super.key,
    required this.media,
    required this.onChanged,
    this.photoRoom = workMaxPhotos,
    this.videoRoom = workMaxVideos,
    this.enabled = true,
  });
  final List<DraftMedia> media;
  final ValueChanged<List<DraftMedia>> onChanged;
  final int photoRoom, videoRoom;
  final bool enabled;

  @override
  State<WorkMediaPicker> createState() => _WorkMediaPickerState();
}

class _WorkMediaPickerState extends State<WorkMediaPicker> {
  final _picker = ImagePicker();
  bool _busy = false;
  String? _note;

  List<DraftMedia> get _m => widget.media;
  List<DraftMedia> get _photos => [
    for (final x in _m)
      if (x.kind == 'photo') x,
  ];
  DraftMedia? get _video => _m.where((x) => x.kind == 'video').firstOrNull;
  int get _photosLeft => widget.photoRoom - _photos.length;

  void _set(List<DraftMedia> next, {String? note}) {
    HapticFeedback.selectionClick();
    setState(() => _note = note);
    widget.onChanged(next);
  }

  void _say(String m) => setState(() => _note = m);

  Future<ImageSource?> _source({required bool video}) =>
      showDjSheet<ImageSource>(
        context,
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(video ? 'Add a video' : 'Add photos', style: djDisplay(22)),
            const SizedBox(height: 4),
            Text(
              video
                  ? 'Up to 60 seconds. Show the finished work slowly, in good light.'
                  : 'Show the whole job, close up and from a step back.',
              style: dj(14, color: DJ.mute, height: 1.4),
            ),
            const SizedBox(height: 16),
            DjButton(
              video ? 'Record now' : 'Take a photo',
              icon: video
                  ? Symbols.videocam_rounded
                  : Symbols.photo_camera_rounded,
              onPressed: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
            DjButton(
              'Choose from gallery',
              icon: Symbols.photo_library_rounded,
              variant: BtnVariant.secondary,
              onPressed: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      );

  String _cameraProblem(PlatformException e) =>
      e.code.contains('access_denied') || e.code.contains('permission')
      ? 'D-JOBS can’t use the camera. Allow it in your phone’s Settings, or choose from the gallery.'
      : 'Couldn’t open the camera. Try again, or choose from the gallery.';

  Future<void> _addPhoto() async {
    dropFocus();
    if (_busy || !widget.enabled) return;
    if (_photosLeft <= 0)
      return _say(
        'Up to ${widget.photoRoom} photo${widget.photoRoom == 1 ? '' : 's'} here.',
      );
    final src = await _source(video: false);
    if (src == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final picked = src == ImageSource.gallery
          ? await _picker.pickMultiImage(
              maxWidth: 1800,
              imageQuality: 82,
              limit: _photosLeft > 1 ? _photosLeft : null,
            )
          : [
              ?await _picker.pickImage(
                source: src,
                maxWidth: 1800,
                imageQuality: 82,
              ),
            ];
      if (!mounted || picked.isEmpty) return;
      if (src == ImageSource.camera) {
        final choice = await previewPhoto(
          context,
          await File(picked.first.path).readAsBytes(),
          title: 'Use this photo of the work?',
          hint: 'Show the whole job clearly, in good light.',
        );
        if (!mounted || choice == null) return;
        if (choice == PhotoChoice.again) {
          setState(() => _busy = false);
          return await _addPhoto();
        }
      }
      final add = <DraftMedia>[];

      String? note;
      for (final x in picked) {
        if (add.length >= _photosLeft) {
          note = 'Only ${widget.photoRoom} photos fit: the rest were left out.';
          break;
        }
        if (!workPhotoTypes.contains(_ext(x.path))) {
          note = 'Only JPEG or PNG photos can be sent. A photo was left out: take it with the camera instead.';
          continue;
        }
        if (await File(x.path).length() > workPhotoBytes) {
          note = 'A photo was over 5 MB and was left out.';
          continue;
        }
        add.add(DraftMedia(kind: 'photo', path: x.path));
      }
      if (!mounted) return;
      if (add.isEmpty) return _say(note ?? 'No photo was added.');
      _set([..._m, ...add], note: note);
    } on PlatformException catch (e) {
      if (mounted) _say(_cameraProblem(e));
    } catch (_) {
      if (mounted) _say('Couldn’t add that photo. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addVideo() async {
    dropFocus();
    if (_busy || !widget.enabled) return;
    final src = await _source(video: true);
    if (src == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final x = await _picker.pickVideo(
        source: src,
        maxDuration: const Duration(seconds: workMaxVideoSeconds),
      );
      if (x == null || !mounted) return;
      if (!workVideoTypes.contains(_ext(x.path))) {
        return _say(
          'This kind of video can’t be sent. Use MP4, MOV, 3GP or WebM: recording here with the camera works.',
        );
      }
      final size = await File(x.path).length();
      if (size > workVideoBytes) {
        return _say(
          'This video is ${(size / 1024 / 1024).round()} MB. The most is 25 MB: record a shorter one (about 20 seconds).',
        );
      }
      var secs = 0;
      final c = VideoPlayerController.file(File(x.path));
      try {
        await c.initialize().timeout(const Duration(seconds: 10));
        secs = c.value.duration.inSeconds;
      } catch (_) {
        // Some phones can't preview every video; the server still checks it.
      } finally {
        await c.dispose();
      }
      if (secs > workMaxVideoSeconds)
        return _say(
          'Videos can be up to 60 seconds. This one is ${_clock(secs)}.',
        );
      if (!mounted) return;
      _set([
        ..._m.where((e) => e.kind != 'video'),
        DraftMedia(
          kind: 'video',
          path: x.path,
          seconds: secs.clamp(1, workMaxVideoSeconds),
        ),
      ]);
    } on PlatformException catch (e) {
      if (mounted) _say(_cameraProblem(e));
    } catch (_) {
      if (mounted) _say('Couldn’t add that video. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPhotos(int start) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _LocalPhotoPage(
        paths: [for (final p in _photos) p.path],
        start: start,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final photos = _photos, video = _video;
    final full = widget.photoRoom <= 0 && widget.videoRoom <= 0;
    if (full && _m.isEmpty) {
      return _Hint(
        icon: Symbols.check_circle_rounded,
        text: 'You’ve added the most pictures for this job: 5 photos and 1 video.',
        tone: DJ.teal,
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / 112).floor().clamp(3, 6);
        final size = (box.maxWidth - (cols - 1) * 10) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedSize(
              duration: Duration(milliseconds: calm(context) ? 0 : 260),
              curve: DJ.sheetCurve,
              alignment: Alignment.topLeft,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (video != null)
                    PopIn(
                      key: ValueKey(video.path),
                      child: _VideoThumb(
                        m: video,
                        size: size,
                        onOpen: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _LocalVideoPage(path: video.path),
                          ),
                        ),
                        onRemove: widget.enabled
                            ? () => _set([..._m]..remove(video))
                            : null,
                      ),
                    )
                  else if (widget.videoRoom > 0)
                    _AddTile(
                      key: const ValueKey('add-video'),
                      size: size,
                      icon: Symbols.videocam_rounded,
                      label: 'Video',
                      sub: 'up to 60 s',
                      busy: _busy,
                      onTap: widget.enabled ? _addVideo : null,
                    ),
                  for (final (i, p) in photos.indexed)
                    PopIn(
                      key: ValueKey(p.path),
                      child: _PhotoThumb(
                        m: p,
                        size: size,
                        onOpen: () => _openPhotos(i),
                        onRemove: widget.enabled
                            ? () => _set([..._m]..remove(p))
                            : null,
                      ),
                    ),
                  if (_photosLeft > 0)
                    _AddTile(
                      key: const ValueKey('add-photo'),
                      size: size,
                      icon: Symbols.add_a_photo_rounded,
                      label: 'Photo',
                      sub: '${photos.length}/${widget.photoRoom}',
                      busy: _busy,
                      onTap: widget.enabled ? _addPhoto : null,
                    ),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: Duration(milliseconds: calm(context) ? 0 : 220),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SizeTransition(
                  sizeFactor: a,
                  alignment: Alignment.topCenter,
                  child: c,
                ),
              ),
              child: _note == null
                  ? const SizedBox(
                      width: double.infinity,
                      key: ValueKey('no-note'),
                    )
                  : Padding(
                      key: ValueKey(_note),
                      padding: const EdgeInsets.only(top: 12),
                      child: _Hint(
                        icon: Symbols.info_rounded,
                        text: _note!,
                        tone: DJ.goldInk,
                        bg: DJ.goldSoft,
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Text(
              'Photos: JPEG or PNG, up to 5 MB each. Video: up to 60 seconds and 25 MB.',
              style: dj(12, color: DJ.mute, height: 1.4),
            ),
          ],
        );
      },
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({
    required this.icon,
    required this.text,
    required this.tone,
    this.bg,
  });
  final IconData icon;
  final String text;
  final Color tone;
  final Color? bg;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: bg ?? tone.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tone, fill: 1),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: dj(13, weight: 600, color: tone, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    super.key,
    required this.size,
    required this.icon,
    required this.label,
    required this.sub,
    required this.busy,
    required this.onTap,
  });
  final double size;
  final IconData icon;
  final String label, sub;
  final bool busy;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Add $label',
    child: Tap(
      onTap: busy ? null : onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onTap == null ? .5 : 1,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: DJ.tealSoft,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: DJ.teal.withValues(alpha: .35),
              width: 1.5,
            ),
          ),
          child: busy
              ? Center(child: Spinner(size: 22, color: DJ.teal))
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: DJ.teal, size: 26),
                    const SizedBox(height: 4),
                    Text(label, style: dj(13, weight: 750, color: DJ.teal)),
                    Text(sub, style: dj(11, weight: 650, color: DJ.mute)),
                  ],
                ),
        ),
      ),
    ),
  );
}

class _Remove extends StatelessWidget {
  const _Remove({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Positioned(
    top: 0,
    right: 0,
    child: Semantics(
      button: true,
      label: 'Remove',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: const Color(0xCC0A2430),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: const Icon(
              Symbols.close_rounded,
              size: 15,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}

class _PhotoThumb extends StatelessWidget {
  const _PhotoThumb({
    required this.m,
    required this.size,
    required this.onOpen,
    required this.onRemove,
  });
  final DraftMedia m;
  final double size;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: onOpen,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.file(
              File(m.path),
              fit: BoxFit.cover,
              cacheWidth: 320,
              errorBuilder: (_, _, _) => Container(
                color: DJ.sand,
                child: Icon(Symbols.broken_image_rounded, color: DJ.mute),
              ),
            ),
          ),
        ),
        if (m.uploadedId != null)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: DJ.teal, shape: BoxShape.circle),
              child: const Icon(
                Symbols.cloud_done_rounded,
                size: 13,
                color: Colors.white,
                fill: 1,
              ),
            ),
          ),
        if (onRemove != null) _Remove(onTap: onRemove!),
      ],
    ),
  );
}

class _VideoThumb extends StatelessWidget {
  const _VideoThumb({
    required this.m,
    required this.size,
    required this.onOpen,
    required this.onRemove,
  });
  final DraftMedia m;
  final double size;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: onOpen,
          child: Container(
            decoration: BoxDecoration(
              color: DJ.brandNavy,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Symbols.play_circle_rounded,
                  size: 34,
                  fill: 1,
                  color: Colors.white,
                ),
                const SizedBox(height: 4),
                Text(
                  'Video · ${_clock(m.seconds)}',
                  style: dj(11.5, weight: 700, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        if (onRemove != null) _Remove(onTap: onRemove!),
      ],
    ),
  );
}

/// The picked photos, full screen, before they're sent.
class _LocalPhotoPage extends StatefulWidget {
  const _LocalPhotoPage({required this.paths, required this.start});
  final List<String> paths;
  final int start;
  @override
  State<_LocalPhotoPage> createState() => _LocalPhotoPageState();
}

class _LocalPhotoPageState extends State<_LocalPhotoPage> {
  late final _pages = PageController(initialPage: widget.start);
  late int _i = widget.start;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: widget.paths.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: Image.file(
                    File(widget.paths[i]),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Text(
                      'This photo couldn’t load.',
                      style: dj(15, color: Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Symbols.close_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
            if (widget.paths.length > 1)
              Positioned(
                top: 20,
                right: 20,
                child: Text(
                  '${_i + 1} / ${widget.paths.length}',
                  style: dj(14, weight: 700, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The picked video, full screen, before it's sent.
class _LocalVideoPage extends StatefulWidget {
  const _LocalVideoPage({required this.path});
  final String path;
  @override
  State<_LocalVideoPage> createState() => _LocalVideoPageState();
}

class _LocalVideoPageState extends State<_LocalVideoPage> {
  late final VideoPlayerController _c = VideoPlayerController.file(
    File(widget.path),
  );
  bool _ready = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() => mounted ? setState(() {}) : null);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _c.play();
    }, onError: (Object _) => mounted ? setState(() => _failed = true) : null);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: _failed
                    ? Text(
                        'This video can’t be shown here. It can still be sent.',
                        textAlign: TextAlign.center,
                        style: dj(15, color: Colors.white70),
                      )
                    : !_ready
                    ? const CircularProgressIndicator(color: Colors.white)
                    : GestureDetector(
                        onTap: () => v.isPlaying ? _c.pause() : _c.play(),
                        child: AspectRatio(
                          aspectRatio: v.aspectRatio,
                          child: VideoPlayer(_c),
                        ),
                      ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(
                    Symbols.close_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
              if (_ready)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: VideoProgressIndicator(
                    _c,
                    allowScrubbing: true,
                    colors: VideoProgressColors(
                      playedColor: DJ.accent,
                      bufferedColor: Colors.white30,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A job's pictures in groups: Before (the booking), Work done (the artisan), After (the customer).
class StagedJobMedia extends StatelessWidget {
  const StagedJobMedia({
    super.key,
    required this.media,
    required this.who,
    this.height = 76,
    this.stages = MediaStage.values,
  });

  /// Under each group's name, e.g. {workDone: 'by Kofi', after: 'by you'}.
  final Map<MediaStage, String> who;
  final JobMediaList media;
  final double height;
  final List<MediaStage> stages;

  static String title(MediaStage s) => switch (s) {
    MediaStage.before => 'Before',
    MediaStage.workDone => 'Work done',
    MediaStage.after => 'After',
  };

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final s in stages)
        if (mediaOf(media, s).where((m) => m['url'] != null).isNotEmpty)
          (s, mediaOf(media, s)),
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (s, items)) in groups.indexed) ...[
          if (i > 0) const SizedBox(height: 14),
          Row(
            children: [
              Pill(
                title(s).toUpperCase(),
                tone: switch (s) {
                  MediaStage.before => PillTone.neutral,
                  MediaStage.workDone => PillTone.teal,
                  MediaStage.after => PillTone.gold,
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [?who[s], _count(items)].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: dj(12.5, weight: 600, color: DJ.mute),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          JobMediaStrip(media: items, height: height),
        ],
      ],
    );
  }

  static String _count(JobMediaList items) {
    final p = items.where((m) => m['kind'] == 'photo').length;
    final v = items.where((m) => m['kind'] == 'video').length;
    final n = items.where((m) => m['kind'] == 'voice').length;
    return [
      if (p > 0) '$p photo${p == 1 ? '' : 's'}',
      if (v > 0) '$v video${v == 1 ? '' : 's'}',
      if (n > 0) 'voice note',
    ].join(', ');
  }
}

enum _Phase { idle, uploading, sending }

/// "Add photos of the work done": pick, send, then do the action with the ids.
/// Never loses what was picked: a failed or stopped send keeps every picture and what
/// was already uploaded; trying again picks up where it stopped.
class WorkMediaScreen extends StatefulWidget {
  const WorkMediaScreen({
    super.key,
    required this.draftKey,
    required this.title,
    required this.lead,
    required this.action,
    required this.submit,
    this.sent = const [],
    this.optional = false,
    this.skipLabel,
    this.privacy =
        'Only the customer, the artisan and D-JOBS staff can see these.',
    this.send,
    this.icon = Symbols.add_a_photo_rounded,
    this.sentTitle = 'Already with the job',
  });

  /// Keeps the picks while the screen is closed (one per job and step).
  final String draftKey;
  final String title, lead, privacy, sentTitle;
  final IconData icon;

  /// This person's pictures already with the job: they count towards the limits.
  final JobMediaList sent;

  /// The action works without pictures (the artisan's "Mark complete").
  final bool optional;

  /// The button: [n] pictures picked.
  final String Function(int n) action;

  /// After a failed send: do the action without the pictures (only when [optional]).
  final String? skipLabel;

  /// Does the action with the uploaded ids; null when done, else why not (shown as it is).
  final Future<String?> Function(List<String> ids) submit;

  /// Uploads one picture and returns its id; null when nothing is uploaded (the demo).
  final Future<String> Function(DraftMedia m)? send;

  @override
  State<WorkMediaScreen> createState() => _WorkMediaScreenState();
}

class _WorkMediaScreenState extends State<WorkMediaScreen> {
  late List<DraftMedia> _media = WorkDrafts.of(widget.draftKey);
  _Phase _phase = _Phase.idle;
  int _done = 0, _total = 0;
  bool _stop = false, _failed = false;
  String? _error, _info;

  ({int photos, int videos}) get _room => workRoom(widget.sent);

  void _change(List<DraftMedia> m) {
    setState(() {
      _media = m;
      _info = null;
      if (m.isEmpty) _error = null;
    });
    WorkDrafts.keep(widget.draftKey, m);
  }

  Future<void> _go({bool without = false}) async {
    if (_phase != _Phase.idle) return;
    FocusScope.of(context).unfocus();
    final list = without ? <DraftMedia>[] : [..._media];
    if (list.isEmpty && !widget.optional) {
      return setState(
        () => _error = 'Add at least one photo or a video first.',
      );
    }
    var ids = <String>[];
    if (list.isNotEmpty && widget.send != null) {
      final gone = [
        for (final m in list)
          if (m.uploadedId == null && !File(m.path).existsSync()) m,
      ];
      if (gone.isNotEmpty) {
        _change([
          for (final m in _media)
            if (!gone.contains(m)) m,
        ]);
        return setState(
          () => _error = gone.length == 1
              ? 'A picture was no longer on this phone and was taken out. Add it again if you need it.'
              : '${gone.length} pictures were no longer on this phone and were taken out. Add them again if you need them.',
        );
      }
      setState(() {
        _phase = _Phase.uploading;
        _stop = false;
        _error = null;
        _info = null;
      });
      try {
        ids = await uploadWorkMedia(
          list,
          send: widget.send!,
          stop: () => _stop,
          onProgress: (d, t) => mounted
              ? setState(() {
                  _done = d;
                  _total = t;
                })
              : null,
        );
      } on UploadStopped {
        if (!mounted) return;
        return setState(() {
          _phase = _Phase.idle;
          _info = 'Stopped. Nothing was lost: what was already sent is kept for when you try again.';
        });
      } catch (e) {
        if (!mounted) return;
        WorkDrafts.keep(widget.draftKey, _media);
        return setState(() {
          _phase = _Phase.idle;
          _failed = true;
          _error = uploadProblem(e);
        });
      }
      if (!mounted) return;
    }
    setState(() {
      _phase = _Phase.sending;
      _error = null;
      _info = null;
    });
    final err = await widget.submit(ids);
    if (!mounted) return;
    if (err == null) {
      WorkDrafts.clear(widget.draftKey);
      unawaited(HapticFeedback.mediumImpact());
      Navigator.of(context).pop(true);
      return;
    }
    if (mediaMissing(err)) {
      for (final m in _media) {
        m.uploadedId = null; // expired on the server: send them again
      }
    }
    WorkDrafts.keep(widget.draftKey, _media);
    setState(() {
      _phase = _Phase.idle;
      _failed = true;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final room = _room, idle = _phase == _Phase.idle;
    final sent = widget.sent.where((m) => m['url'] != null).toList();
    return PopScope(
      canPop: idle,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _phase == _Phase.uploading) setState(() => _stop = true);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  TopBar(
                    onBack: idle
                        ? () => Navigator.of(context).maybePop()
                        : null,
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                      children: [
                        Reveal(
                          child: Row(
                            children: [
                              IconTile(
                                widget.icon,
                                size: 52,
                                radius: 16,
                                bg: DJ.tealSoft,
                                fg: DJ.teal,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(widget.title, style: djDisplay(26)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Reveal(
                          index: 1,
                          child: Text(
                            widget.lead,
                            style: dj(15, color: DJ.mute, height: 1.5),
                          ),
                        ),
                        if (sent.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Reveal(
                            index: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.sentTitle,
                                  style: dj(14, weight: 750),
                                ),
                                const SizedBox(height: 8),
                                JobMediaStrip(media: sent, height: 64),
                                const SizedBox(height: 6),
                                Text(
                                  room.photos == 0 && room.videos == 0
                                      ? 'These stay with the job.'
                                      : 'These stay with the job. You can add ${[if (room.photos > 0) '${room.photos} more photo${room.photos == 1 ? '' : 's'}', if (room.videos > 0) 'a video'].join(' and ')}.',
                                  style: dj(12.5, color: DJ.mute, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Reveal(
                          index: 3,
                          child: DjCard(
                            child: WorkMediaPicker(
                              media: _media,
                              onChanged: _change,
                              photoRoom: room.photos,
                              videoRoom: room.videos,
                              enabled: idle,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Reveal(
                          index: 4,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Symbols.lock_rounded,
                                size: 16,
                                color: DJ.mute,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.privacy,
                                  style: dj(12.5, color: DJ.mute, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FooterBar(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Right above the button, so it's seen however long the page is.
                        AnimatedSwitcher(
                          duration: Duration(
                            milliseconds: calm(context) ? 0 : 240,
                          ),
                          transitionBuilder: (c, a) => FadeTransition(
                            opacity: a,
                            child: SizeTransition(
                              sizeFactor: a,
                              alignment: Alignment.bottomCenter,
                              child: c,
                            ),
                          ),
                          child: _error != null
                              ? KeyedSubtree(
                                  key: ValueKey(_error),
                                  child: ErrorBanner(_error!),
                                )
                              : _info != null
                              ? Padding(
                                  key: ValueKey(_info),
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _Hint(
                                    icon: Symbols.pause_circle_rounded,
                                    text: _info!,
                                    tone: DJ.goldInk,
                                    bg: DJ.goldSoft,
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        AnimatedSwitcher(
                          duration: Duration(
                            milliseconds: calm(context) ? 0 : 240,
                          ),
                          transitionBuilder: (c, a) => FadeTransition(
                            opacity: a,
                            child: SizeTransition(
                              sizeFactor: a,
                              alignment: Alignment.bottomCenter,
                              child: c,
                            ),
                          ),
                          child: _phase == _Phase.uploading
                              ? _uploading()
                              : _buttons(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _uploading() => Column(
    key: const ValueKey('uploading'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Spinner(size: 18, color: DJ.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _stop
                  ? 'Stopping after this picture…'
                  : 'Sending pictures: ${min(_done + 1, _total)} of $_total',
              style: dj(14.5, weight: 750),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _total == 0 ? 0 : _done / _total),
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: 6,
            backgroundColor: DJ.sand,
            color: DJ.teal,
          ),
        ),
      ),
      const SizedBox(height: 10),
      DjButton(
        'Stop',
        variant: BtnVariant.ghost,
        height: 46,
        onPressed: _stop ? null : () => setState(() => _stop = true),
      ),
    ],
  );

  Widget _buttons() {
    final n = _media.length, sending = _phase == _Phase.sending;
    return Column(
      key: const ValueKey('buttons'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DjButton(
          sending
              ? 'Sending…'
              : (_failed && _error != null ? 'Try again' : widget.action(n)),
          icon: _failed && _error != null
              ? Symbols.refresh_rounded
              : Symbols.task_alt_rounded,
          variant: BtnVariant.gold,
          loading: sending,
          onPressed: sending || (n == 0 && !widget.optional)
              ? null
              : () => _go(),
        ),
        if (widget.optional &&
            widget.skipLabel != null &&
            _failed &&
            n > 0 &&
            !sending) ...[
          const SizedBox(height: 8),
          DjButton(
            widget.skipLabel!,
            variant: BtnVariant.ghost,
            height: 46,
            onPressed: () => _go(without: true),
          ),
        ],
      ],
    );
  }
}
