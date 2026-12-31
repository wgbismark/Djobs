import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';

/// A photo, video or voice note picked for a request, on the phone until it is sent.
class DraftMedia {
  DraftMedia({required this.kind, required this.path, this.seconds = 0});
  final String kind; // photo, video or voice
  final String path;
  final int seconds;

  /// Its id once uploaded (kept, so a resend doesn't upload it twice).
  String? uploadedId;

  String get name => path.split(RegExp(r'[/\\]')).last;
}

/// The API's limits (POST /jobs/media).
const maxPhotos = 5, maxVideoSeconds = 60, maxVoiceSeconds = 120;
const _maxVideoBytes = 25 * 1024 * 1024, _maxSmallBytes = 5 * 1024 * 1024;

/// "Show us the problem": one video, one voice note and up to five photos, all real.
class AttachmentPicker extends StatefulWidget {
  const AttachmentPicker({super.key, required this.media, required this.onChanged});
  final List<DraftMedia> media;
  final ValueChanged<List<DraftMedia>> onChanged;
  @override
  State<AttachmentPicker> createState() => _AttachmentPickerState();
}

class _AttachmentPickerState extends State<AttachmentPicker> {
  final _picker = ImagePicker();
  final _rec = AudioRecorder();
  bool _recording = false;
  final _clock = Stopwatch();
  Timer? _tick;

  List<DraftMedia> get _m => widget.media;
  DraftMedia? get _video => _m.where((x) => x.kind == 'video').firstOrNull;
  DraftMedia? get _voice => _m.where((x) => x.kind == 'voice').firstOrNull;
  List<DraftMedia> get _photos => _m.where((x) => x.kind == 'photo').toList();

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(m)));

  void _set(List<DraftMedia> next) {
    HapticFeedback.selectionClick();
    widget.onChanged(next);
  }

  Future<ImageSource?> _source(String what) => showDjSheet<ImageSource>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(what, style: djDisplay(22)),
        const SizedBox(height: 14),
        DjButton(what.contains('video') ? 'Record now' : 'Take a photo', icon: what.contains('video') ? Symbols.videocam_rounded : Symbols.photo_camera_rounded, onPressed: () => Navigator.pop(ctx, ImageSource.camera)),
        const SizedBox(height: 8),
        DjButton('Choose from gallery', icon: Symbols.photo_library_rounded, variant: BtnVariant.secondary, onPressed: () => Navigator.pop(ctx, ImageSource.gallery)),
      ],
    ),
  );

  Future<void> _addVideo() async {
    dropFocus();
    final src = await _source('Add a video (up to 1 minute)');
    if (src == null) return;
    final x = await _picker.pickVideo(source: src, maxDuration: const Duration(seconds: maxVideoSeconds));
    if (x == null || !mounted) return;
    if (await File(x.path).length() > _maxVideoBytes) return _say('That video is too big (over 25 MB). Record a shorter one.');
    final c = VideoPlayerController.file(File(x.path));
    var secs = 0;
    try {
      await c.initialize();
      secs = c.value.duration.inSeconds;
    } catch (_) {
    } finally {
      await c.dispose();
    }
    if (secs > maxVideoSeconds) return _say('Videos can be up to 1 minute. This one is ${secs}s.');
    _set([..._m.where((e) => e.kind != 'video'), DraftMedia(kind: 'video', path: x.path, seconds: secs.clamp(1, maxVideoSeconds))]);
  }

  Future<void> _addPhoto() async {
    dropFocus();
    if (_photos.length >= maxPhotos) return _say('Up to $maxPhotos photos.');
    final src = await _source('Add a photo');
    if (src == null) return;
    final picked = src == ImageSource.gallery
        ? await _picker.pickMultiImage(maxWidth: 1800, imageQuality: 80, limit: maxPhotos - _photos.length)
        : [?await _picker.pickImage(source: src, maxWidth: 1800, imageQuality: 80)];
    if (picked.isEmpty || !mounted) return;
    if (src == ImageSource.camera) {
      final choice = await previewPhoto(context, await File(picked.first.path).readAsBytes(), hint: 'Show the problem clearly, in good light.');
      if (!mounted || choice == null) return;
      if (choice == PhotoChoice.again) return _addPhoto();
    }
    final add = <DraftMedia>[];
    for (final x in picked.take(maxPhotos - _photos.length)) {
      if (await File(x.path).length() > _maxSmallBytes) {
        _say('A photo was over 5 MB and was left out.');
        continue;
      }
      add.add(DraftMedia(kind: 'photo', path: x.path));
    }
    _set([..._m, ...add]);
  }

  Future<void> _startVoice() async {
    if (!await _rec.hasPermission()) return _say('Allow the microphone to record a voice note.');
    final path = '${Directory.systemTemp.path}/djobs_job_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000), path: path);
    HapticFeedback.mediumImpact();
    _clock
      ..reset()
      ..start();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_clock.elapsed.inSeconds >= maxVoiceSeconds) _stopVoice();
      if (mounted) setState(() {});
    });
    setState(() => _recording = true);
  }

  Future<void> _stopVoice({bool keep = true}) async {
    _tick?.cancel();
    _clock.stop();
    final path = await _rec.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (!keep || path == null || _clock.elapsed.inMilliseconds < 1000) return;
    _set([..._m.where((e) => e.kind != 'voice'), DraftMedia(kind: 'voice', path: path, seconds: _clock.elapsed.inSeconds.clamp(1, maxVoiceSeconds))]);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _video, n = _voice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSize(
          duration: Duration(milliseconds: calm(context) ? 0 : 260),
          curve: DJ.sheetCurve,
          child: _recording
              ? _RecordingBar(elapsed: _clock.elapsed, onStop: _stopVoice, onCancel: () => _stopVoice(keep: false))
              : Row(
                  children: [
                    Expanded(
                      child: v == null
                          ? _BigButton(icon: Symbols.videocam_rounded, tint: DJ.teal, title: 'Add video', sub: 'Up to 1 minute', onTap: _addVideo)
                          : _VideoTile(m: v, onDelete: () => _set([..._m]..remove(v))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: n == null
                          ? _BigButton(icon: Symbols.mic_rounded, tint: const Color(0xFF6366F1), title: 'Voice note', sub: 'Up to 2 minutes', onTap: _startVoice)
                          : _VoiceTile(m: n, onDelete: () => _set([..._m]..remove(n))),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 78,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in _photos)
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 6),
                  child: PopIn(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            if (await viewPhoto(context, FileImage(File(p.path)), title: 'Your photo') && mounted) _set([..._m]..remove(p));
                          },
                          child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(p.path), width: 68, height: 68, fit: BoxFit.cover, cacheWidth: 200)),
                        ),

                        Positioned(
                          right: -6,
                          top: -6,
                          child: Tap(
                            onTap: () => _set([..._m]..remove(p)),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(color: DJ.navy, shape: BoxShape.circle, border: Border.all(color: DJ.paper, width: 2)),
                              child: Icon(Symbols.close_rounded, size: 14, color: DJ.paper),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_photos.length < maxPhotos)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Tap(
                    onTap: _addPhoto,
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: DJ.line, width: 1.5)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Symbols.add_a_photo_rounded, color: DJ.teal, size: 22),
                          const SizedBox(height: 2),
                          Text('${_photos.length}/$maxPhotos', style: dj(11, weight: 700, color: DJ.mute)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.icon, required this.tint, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final Color tint;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      height: 112,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.lift()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: tint.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icon, size: 22, color: tint, fill: 1),
          ),
          const Spacer(),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(15, weight: 750)),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.mute)),
        ],
      ),
    ),
  );
}

class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.elapsed, required this.onStop, required this.onCancel});
  final Duration elapsed;
  final VoidCallback onStop, onCancel;
  @override
  Widget build(BuildContext context) => Container(
    height: 112,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(20)),
    child: Row(
      children: [
        IconBtn(Symbols.delete_rounded, color: DJ.red, onTap: onCancel),
        const SizedBox(width: 6),
        PulseDot(color: DJ.red, size: 10),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}', style: dj(22, weight: 800, color: DJ.red, tabular: true)),
              Text('Recording… speak about the problem', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.red)),
            ],
          ),
        ),
        Tap(
          onTap: onStop,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: DJ.red, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [const Icon(Symbols.stop_rounded, fill: 1, size: 18, color: Colors.white), const SizedBox(width: 4), Text('Done', style: dj(14, weight: 750, color: Colors.white))]),
          ),
        ),
      ],
    ),
  );
}

class _VideoTile extends StatefulWidget {
  const _VideoTile({required this.m, required this.onDelete});
  final DraftMedia m;
  final VoidCallback onDelete;
  @override
  State<_VideoTile> createState() => _VideoTileState();
}

class _VideoTileState extends State<_VideoTile> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.m.path));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (mounted) setState(() => _ready = true);
    }, onError: (Object _) {});
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: SizedBox(
      height: 112,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Colors.black, child: _ready ? FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: _c.value.size.width, height: _c.value.size.height, child: VideoPlayer(_c))) : null),
          Tap(
            onTap: () => _c.value.isPlaying ? _c.pause() : (_c..seekTo(Duration.zero)).play(),
            child: Center(child: Icon(_c.value.isPlaying ? Symbols.pause_circle_rounded : Symbols.play_circle_rounded, size: 40, fill: 1, color: Colors.white)),
          ),
          Positioned(left: 8, bottom: 6, child: Text('0:${widget.m.seconds.toString().padLeft(2, '0')}', style: dj(12, weight: 800, color: Colors.white))),
          Positioned(top: 6, right: 6, child: IconBtn(Symbols.delete_rounded, size: 32, iconSize: 18, bg: const Color(0x99000000), color: Colors.white, onTap: widget.onDelete)),
        ],
      ),
    ),
  );
}

class _VoiceTile extends StatefulWidget {
  const _VoiceTile({required this.m, required this.onDelete});
  final DraftMedia m;
  final VoidCallback onDelete;
  @override
  State<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<_VoiceTile> {
  final _p = AudioPlayer();
  bool _playing = false;
  StreamSubscription<void>? _done;

  @override
  void initState() {
    super.initState();
    _done = _p.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _done?.cancel();
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const tint = Color(0xFF6366F1);
    return Container(
      height: 112,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: tint.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Tap(
                onTap: () async {
                  if (_playing) {
                    await _p.stop();
                  } else {
                    await _p.play(DeviceFileSource(widget.m.path));
                  }
                  if (mounted) setState(() => _playing = !_playing);
                },
                child: Icon(_playing ? Symbols.stop_circle_rounded : Symbols.play_circle_rounded, size: 38, fill: 1, color: tint),
              ),
              const Spacer(),
              IconBtn(Symbols.delete_rounded, size: 32, iconSize: 18, color: tint, onTap: widget.onDelete),
            ],
          ),
          const Spacer(),
          Text('Voice note', style: dj(14.5, weight: 750)),
          Text('${widget.m.seconds ~/ 60}:${(widget.m.seconds % 60).toString().padLeft(2, '0')} · tap to listen', style: dj(12.5, color: DJ.mute)),
        ],
      ),
    );
  }
}
