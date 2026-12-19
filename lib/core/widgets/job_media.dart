import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:video_player/video_player.dart';

import 'package:djobs/core/theme/tokens.dart';

/// A job's photos, video and voice note as the API sends them (JobMedia: id, kind,
/// duration_seconds, url). The links are signed and last 30 minutes, so screens fetch
/// the job again when they open.
typedef JobMediaList = List<Map<String, dynamic>>;

String? firstPhotoUrl(JobMediaList media) =>
    media.where((m) => m['kind'] == 'photo' && m['url'] != null).map((m) => '${m['url']}').firstOrNull;

String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// The real attachments in a row: video (opens full screen), voice note (plays here),
/// photos (open full screen, swipe between them).
class JobMediaStrip extends StatelessWidget {
  const JobMediaStrip({super.key, required this.media, this.height = 96, this.dark = false});
  final JobMediaList media;
  final double height;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final videos = media.where((m) => m['kind'] == 'video' && m['url'] != null).toList();
    final voices = media.where((m) => m['kind'] == 'voice' && m['url'] != null).toList();
    final photos = [for (final m in media) if (m['kind'] == 'photo' && m['url'] != null) '${m['url']}'];
    final poster = photos.firstOrNull;
    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final v in videos)
            _Tile(
              width: height * 1.45,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPage(url: '${v['url']}'))),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (poster != null) Image.network(poster, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: DJ.brandNavy)) else Container(color: DJ.brandNavy),
                  Container(color: Colors.black38),
                  Center(child: Icon(Symbols.play_circle_rounded, fill: 1, size: height * .42, color: Colors.white)),
                  Positioned(
                    right: 8,
                    bottom: 6,
                    child: Text(_clock((v['duration_seconds'] as num?)?.toInt() ?? 0), style: dj(12, weight: 700, color: Colors.white)),
                  ),
                ],
              ),
            ),
          for (final v in voices) _VoiceTile(url: '${v['url']}', seconds: (v['duration_seconds'] as num?)?.toInt() ?? 0, height: height, dark: dark),
          for (final (i, p) in photos.indexed)
            _Tile(
              width: height,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PhotoPage(urls: photos, start: i))),
              child: Hero(
                tag: 'job-photo-$p',
                child: Image.network(
                  p,
                  fit: BoxFit.cover,
                  loadingBuilder: (_, c, e) => e == null ? c : Container(color: DJ.sand, child: const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))),
                  errorBuilder: (_, _, _) => Container(color: DJ.sand, child: Icon(Symbols.broken_image_rounded, color: DJ.mute)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.width, required this.child, required this.onTap});
  final double width;
  final Widget child;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: width,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: DJ.liftSm()),
      child: ClipRRect(borderRadius: BorderRadius.circular(18), child: child),
    ),
  );
}

/// Plays the customer's voice note from its signed link.
class _VoiceTile extends StatefulWidget {
  const _VoiceTile({required this.url, required this.seconds, required this.height, required this.dark});
  final String url;
  final int seconds;
  final double height;
  final bool dark;
  @override
  State<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<_VoiceTile> {
  final _p = AudioPlayer();
  final _subs = <StreamSubscription<Object?>>[];
  bool _playing = false, _loading = false, _failed = false;
  Duration _at = Duration.zero;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_p.onPositionChanged.listen((d) => mounted ? setState(() => _at = d) : null))
      ..add(_p.onPlayerComplete.listen((_) => mounted ? setState(() { _playing = false; _at = Duration.zero; }) : null));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _p.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _p.pause();
      return setState(() => _playing = false);
    }
    setState(() { _loading = true; _failed = false; });
    try {
      if (_at == Duration.zero) {
        await _p.play(UrlSource(widget.url));
      } else {
        await _p.resume();
      }
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.dark ? DJ.cream : DJ.navy;
    final total = widget.seconds <= 0 ? 1 : widget.seconds;
    final done = (_at.inMilliseconds / (total * 1000)).clamp(0.0, 1.0);
    return Container(
      width: 210,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: widget.dark ? DJ.cream.withValues(alpha: .08) : DJ.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: widget.dark ? null : DJ.liftSm(),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _loading ? null : _toggle,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: DJ.accent, shape: BoxShape.circle),
              child: _loading
                  ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(_playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, fill: 1, color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: done, minHeight: 5, backgroundColor: fg.withValues(alpha: .12), color: DJ.accent),
                ),
                const SizedBox(height: 6),
                Text(
                  _failed ? 'Couldn’t play. Open the job again.' : 'Voice note · ${_clock(_playing || _at > Duration.zero ? _at.inSeconds : widget.seconds)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: dj(12, weight: 600, color: _failed ? DJ.red : fg.withValues(alpha: .7)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The customer's video, full screen, streamed from its signed link.
class VideoPage extends StatefulWidget {
  const VideoPage({super.key, required this.url});
  final String url;
  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _ready = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() => mounted ? setState(() {}) : null);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _c.play();
    }, onError: (Object _) {
      if (mounted) setState(() => _failed = true);
    });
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
                    ? Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text('This video couldn’t load. The link lasts 30 minutes: go back and open the job again.', textAlign: TextAlign.center, style: dj(15, color: Colors.white70, height: 1.5)),
                      )
                    : !_ready
                    ? const CircularProgressIndicator(color: Colors.white)
                    : GestureDetector(
                        onTap: () => v.isPlaying ? _c.pause() : _c.play(),
                        child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_c)),
                      ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Symbols.close_rounded, color: Colors.white, size: 28)),
              ),
              if (_ready)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => v.isPlaying ? _c.pause() : _c.play(),
                        icon: Icon(v.isPlaying ? Symbols.pause_rounded : Symbols.play_arrow_rounded, fill: 1, color: Colors.white, size: 30),
                      ),
                      Expanded(child: VideoProgressIndicator(_c, allowScrubbing: true, colors: VideoProgressColors(playedColor: DJ.accent, bufferedColor: Colors.white30, backgroundColor: Colors.white12))),
                      const SizedBox(width: 10),
                      Text('${_clock(v.position.inSeconds)} / ${_clock(v.duration.inSeconds)}', style: dj(12.5, weight: 600, color: Colors.white)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The customer's photos, full screen: swipe between them, pinch to zoom.
class PhotoPage extends StatefulWidget {
  const PhotoPage({super.key, required this.urls, this.start = 0});
  final List<String> urls;
  final int start;
  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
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
              itemCount: widget.urls.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: Hero(
                    tag: 'job-photo-${widget.urls[i]}',
                    child: Image.network(widget.urls[i], fit: BoxFit.contain, errorBuilder: (_, _, _) => Text('This photo couldn’t load.', style: dj(15, color: Colors.white70))),
                  ),
                ),
              ),
            ),
            Positioned(top: 8, left: 8, child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Symbols.close_rounded, color: Colors.white, size: 28))),
            if (widget.urls.length > 1)
              Positioned(top: 20, right: 20, child: Text('${_i + 1} / ${widget.urls.length}', style: dj(14, weight: 700, color: Colors.white))),
          ],
        ),
      ),
    ),
  );
}
