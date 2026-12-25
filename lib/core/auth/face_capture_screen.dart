import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// One face check try: a clear selfie plus the frames taken while the head turns.
class FaceCapture {
  const FaceCapture(this.selfie, this.frames);
  final Uint8List selfie;
  final List<Uint8List> frames;
}

typedef FaceCaptureLauncher = Future<FaceCapture?> Function(BuildContext context);

/// Opens our own front camera. Returns null when the person closes it.
Future<FaceCapture?> openFaceCapture(BuildContext context) =>
    Navigator.of(context).push<FaceCapture>(
      PageRouteBuilder(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => const FaceCaptureScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(begin: .96, end: 1.0).animate(
              CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
      ),
    );

enum _Phase { opening, denied, failed, ready, countdown, turning, review }

/// Front camera → hold still (3-2-1) → selfie → 4 frames while the head turns → check it → send.
class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key});

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _frameCount = 4; // the server wants 3 to 5
  static const _frameEvery = Duration(milliseconds: 550); // about 2 seconds in all
  static const _maxFrame = 2 * 1024 * 1024;
  static const _maxSelfie = 5 * 1024 * 1024;
  static const _bg = Color(0xFF061720);

  CameraController? _camera;
  _Phase _phase = _Phase.opening;
  String? _problem;
  int _count = 3;
  int _got = 0;
  int _run = 0; // bumps to cancel a capture in progress
  bool _flash = false;
  Uint8List? _selfie;
  List<Uint8List> _frames = const [];

  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final AnimationController _breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _run++;
    _sway.dispose();
    _breathe.dispose();
    final c = _camera;
    _camera = null;
    unawaited(c?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _camera;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // The permission dialog also makes the app inactive: only let go of a camera that is running.
      if (c == null || !c.value.isInitialized) return;
      _run++;
      _camera = null;
      unawaited(c.dispose());
      _sway.stop();
      if (mounted && _phase != _Phase.review) {
        setState(() {
          _phase = _Phase.opening;
          _got = 0;
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        _camera == null &&
        _phase != _Phase.review) {
      unawaited(_open());
    }
  }

  bool _alive(int run) => mounted && run == _run;

  Future<void> _open() async {
    final run = ++_run;
    setState(() {
      _phase = _Phase.opening;
      _problem = null;
    });
    CameraController? c;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('NoCamera', null);
      final front = cams.firstWhere(
        (x) => x.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      c = CameraController(
        front,
        ResolutionPreset.high, // about 720p: clear, well under the size limits
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _camera = c;
      await c.initialize();
      try {
        await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } on Object {
        // Not every phone allows it; the photos are fine either way.
      }
      try {
        await c.setFlashMode(FlashMode.off);
      } on Object {
        // Front cameras usually have no flash.
      }
      if (!_alive(run) || _camera != c) {
        if (_camera != c) await c.dispose();
        return;
      }
      setState(() => _phase = _Phase.ready);
    } on CameraException catch (e) {
      if (_camera == c) _camera = null;
      unawaited(c?.dispose());
      if (!_alive(run)) return;
      final code = e.code.toLowerCase();
      final denied = code.contains('denied') ||
          code.contains('permission') ||
          code.contains('restricted');
      setState(() {
        _phase = denied ? _Phase.denied : _Phase.failed;
        _problem = denied
            ? 'D-JOBS needs your camera for the face check.'
            : code == 'nocamera'
            ? 'This phone has no camera we can use.'
            : 'The camera could not start. Close other apps using it and try again.';
      });
    } on Object {
      if (_camera == c) _camera = null;
      unawaited(c?.dispose());
      if (!_alive(run)) return;
      setState(() {
        _phase = _Phase.failed;
        _problem = 'The camera could not start. Please try again.';
      });
    }
  }

  Future<Uint8List?> _shot(CameraController c) async {
    if (!c.value.isInitialized || c.value.isTakingPicture) return null;
    try {
      final x = await c.takePicture();
      final bytes = await x.readAsBytes();
      try {
        if (x.path.isNotEmpty) File(x.path).deleteSync();
      } on FileSystemException {
        // Already gone.
      }
      return bytes;
    } on CameraException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  void _blink() {
    setState(() => _flash = true);
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _flash = false);
    });
  }

  Future<void> _go() async {
    final c = _camera;
    if (c == null || !c.value.isInitialized || _phase != _Phase.ready) return;
    final run = ++_run;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _phase = _Phase.countdown;
      _count = 3;
      _got = 0;
    });
    for (var i = 3; i > 0; i--) {
      setState(() => _count = i);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!_alive(run)) return;
    }

    // 1) The selfie: looking straight, from the live camera (never the gallery).
    final selfie = await _shot(c);
    if (!_alive(run)) return;
    if (selfie == null) return _retry('The photo did not work. Please try again.');
    if (selfie.length > _maxSelfie) {
      return _retry('The photo was too large. Please try again.');
    }
    // A black or washed-out picture (camera covered, no light) is caught here, before sending.
    final light = await _brightness(selfie);
    if (!_alive(run)) return;
    if (light != null && light < .06) {
      return _retry('It’s too dark, or something is covering the camera. Face a light and try again.');
    }
    if (light != null && light > .97) {
      return _retry('It’s too bright. Move away from strong light behind or in front of you.');
    }
    _blink();
    unawaited(HapticFeedback.lightImpact());

    // 2) The frames: the head slowly turning a little left and right.
    setState(() => _phase = _Phase.turning);
    _sway.repeat(reverse: true);
    final frames = <Uint8List>[];
    final clock = Stopwatch()..start();
    for (var i = 0; i < _frameCount; i++) {
      final wait = _frameEvery * (i + 1) - clock.elapsed;
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!_alive(run)) return;
      final f = await _shot(c);
      if (!_alive(run)) return;
      if (f != null && f.length <= _maxFrame) {
        frames.add(f);
        unawaited(HapticFeedback.selectionClick());
        setState(() => _got = frames.length);
      }
    }
    _sway.stop();
    if (frames.length < 2) {
      return _retry('We could not take the turning pictures. Please try again.');
    }
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _selfie = selfie;
      _frames = frames;
      _phase = _Phase.review;
    });
  }

  /// Average lightness 0–1 of a small copy of the photo; null if it can't be read.
  static Future<double?> _brightness(Uint8List jpg) async {
    try {
      final codec = await ui.instantiateImageCodec(jpg, targetWidth: 40);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      codec.dispose();
      if (data == null || data.lengthInBytes < 4) return null;
      var sum = 0.0;
      for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
        sum += .299 * data.getUint8(i) + .587 * data.getUint8(i + 1) + .114 * data.getUint8(i + 2);
      }
      return sum / (data.lengthInBytes ~/ 4) / 255;
    } catch (_) {
      return null;
    }
  }

  void _retry(String message) {
    _sway.stop();
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _phase = _camera == null ? _Phase.opening : _Phase.ready;
      _problem = message;
      _got = 0;
    });
    if (_camera == null) unawaited(_open());
  }

  /// Back while counting or turning stops the capture instead of leaving.
  void _stop() {
    _run++;
    _sway.stop();
    setState(() {
      _phase = _camera == null ? _Phase.opening : _Phase.ready;
      _got = 0;
    });
    if (_camera == null) unawaited(_open());
  }

  void _again() {
    setState(() {
      _selfie = null;
      _frames = const [];
      _problem = null;
      _got = 0;
      _phase = _camera?.value.isInitialized == true
          ? _Phase.ready
          : _Phase.opening;
    });
    if (_camera == null) unawaited(_open());
  }

  bool get _busy => _phase == _Phase.countdown || _phase == _Phase.turning;

  int get _step => switch (_phase) {
    _Phase.turning => 1,
    _Phase.review => 2,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) _stop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: _bg,
          body: Stack(
            children: [
              const Positioned.fill(child: _Glow()),
              SafeArea(
                child: Column(
                  children: [
                    _header(),
                    const SizedBox(height: 4),
                    _StepRail(step: _step),
                    Expanded(child: _stage()),
                    _words(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                      child: _actions(),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _flash ? .85 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: Container(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
    child: Row(
      children: [
        IconButton(
          tooltip: _busy ? 'Stop' : 'Close',
          onPressed: _busy ? _stop : () => Navigator.maybePop(context),
          icon: const Icon(Symbols.close_rounded, color: DJ.cream),
        ),
        Expanded(
          child: Text(
            'Face check',
            textAlign: TextAlign.center,
            style: dj(16, weight: 750, color: DJ.cream),
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );

  Widget _stage() => LayoutBuilder(
    builder: (context, box) {
      final w = math.min(box.maxWidth * .74, 300.0);
      final h = math.min(w * 1.3, box.maxHeight * .94);
      final ow = math.min(w, h / 1.3);
      final oh = ow * 1.3;
      final c = _camera;
      final live = c != null && c.value.isInitialized;
      final ringColor = switch (_phase) {
        _Phase.countdown => DJ.gold,
        _Phase.turning => const Color(0xFF34D399),
        _Phase.review => const Color(0xFF34D399),
        _Phase.denied || _Phase.failed => const Color(0xFFF87171),
        _ => DJ.cream.withValues(alpha: .7),
      };
      Widget inside;
      if (_phase == _Phase.review && _selfie != null) {
        inside = Image.memory(
          _selfie!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          semanticLabel: 'Your photo',
        );
      } else if (live && _phase != _Phase.denied && _phase != _Phase.failed) {
        final ps = c.value.previewSize;
        inside = FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: ps?.height ?? ow,
            height: ps?.width ?? oh,
            child: CameraPreview(c),
          ),
        );
      } else {
        inside = Container(
          color: Colors.white.withValues(alpha: .05),
          alignment: Alignment.center,
          child: _phase == _Phase.opening
              ? const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: DJ.cream,
                  ),
                )
              : Icon(
                  _phase == _Phase.denied
                      ? Symbols.no_photography_rounded
                      : Symbols.videocam_off_rounded,
                  size: 54,
                  color: DJ.cream.withValues(alpha: .6),
                ),
        );
      }
      return Center(
        child: AnimatedBuilder(
          animation: _breathe,
          builder: (_, child) {
            final pulse = _phase == _Phase.ready ? _breathe.value : 0.0;
            return SizedBox(
              width: ow + 28,
              height: oh + 28,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: ow,
                    height: oh,
                    child: ClipOval(child: child),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RingPainter(
                        color: ringColor,
                        progress: _phase == _Phase.turning
                            ? _got / _frameCount
                            : _phase == _Phase.review
                            ? 1
                            : 0,
                        glow: pulse,
                      ),
                    ),
                  ),
                  if (_phase == _Phase.countdown)
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (w, a) => ScaleTransition(
                        scale: Tween(begin: 1.6, end: 1.0).animate(a),
                        child: FadeTransition(opacity: a, child: w),
                      ),
                      child: Text(
                        '$_count',
                        key: ValueKey(_count),
                        style: djDisplay(86, weight: 800, color: Colors.white)
                            .copyWith(
                              shadows: const [
                                Shadow(blurRadius: 24, color: Colors.black54),
                              ],
                            ),
                      ),
                    ),
                  if (_phase == _Phase.turning)
                    Positioned(bottom: 26, child: _TurnHint(sway: _sway)),
                  if (_phase == _Phase.review)
                    Positioned(
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Symbols.check_rounded,
                          color: Colors.white,
                          size: 26,
                          weight: 700,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
          child: inside,
        ),
      );
    },
  );

  Widget _words() {
    final (String title, String sub) = switch (_phase) {
      _Phase.opening => ('Opening the camera…', 'One moment.'),
      _Phase.denied => (
        'Allow the camera',
        'Tap “Try again” and choose Allow. If nothing shows, open Settings › Apps › D-JOBS › Permissions › Camera.',
      ),
      _Phase.failed => ('Camera problem', _problem ?? 'Please try again.'),
      _Phase.ready => (
        'Put your face inside the oval',
        'Look straight at the camera, then tap the button.',
      ),
      _Phase.countdown => ('Hold still…', 'Look straight at the camera.'),
      _Phase.turning => (
        'Slowly turn your head',
        'A little to the left, then a little to the right.',
      ),
      _Phase.review => (
        'Is your face clear?',
        'Your whole face should be clear, in good light, with nothing covering it.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (w, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .15),
              end: Offset.zero,
            ).animate(a),
            child: w,
          ),
        ),
        child: Column(
          key: ValueKey('$_phase$_problem'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: djDisplay(22, weight: 800, color: DJ.cream),
            ),
            const SizedBox(height: 6),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: dj(
                14,
                color: DJ.cream.withValues(alpha: .74),
                height: 1.4,
              ),
            ),
            if (_phase == _Phase.ready) ...[
              if (_problem != null) ...[
                const SizedBox(height: 10),
                _Note(_problem!),
              ] else ...[
                const SizedBox(height: 12),
                const Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Tip(Symbols.light_mode_rounded, 'Good light'),
                    _Tip(Symbols.face_rounded, 'No cap or sunglasses'),
                    _Tip(Symbols.phone_android_rounded, 'Phone at eye level'),
                  ],
                ),
              ],
            ],
            if (_phase == _Phase.turning) ...[
              const SizedBox(height: 12),
              _Dots(total: _frameCount, done: _got),
            ],
            if (_phase == _Phase.review) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final f in _frames.take(_frameCount))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          f,
                          width: 34,
                          height: 44,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          cacheWidth: 90,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    'Photo + ${_frames.length} turning pictures',
                    style: dj(12.5, weight: 650, color: const Color(0xFF6EE7B7)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    switch (_phase) {
      case _Phase.ready:
        return DjButton(
          'Take my photo',
          icon: Symbols.photo_camera_rounded,
          variant: BtnVariant.gold,
          onPressed: _go,
        );
      case _Phase.countdown:
      case _Phase.turning:
        return DjButton(
          'Stop',
          variant: BtnVariant.secondaryDark,
          onPressed: _stop,
        );
      case _Phase.review:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DjButton(
              'Send my face check',
              icon: Symbols.send_rounded,
              variant: BtnVariant.gold,
              onPressed: () => Navigator.pop(
                context,
                FaceCapture(_selfie!, List.unmodifiable(_frames)),
              ),
            ),
            const SizedBox(height: 8),
            DjButton(
              'Take again',
              icon: Symbols.refresh_rounded,
              variant: BtnVariant.secondaryDark,
              onPressed: _again,
            ),
          ],
        );
      case _Phase.denied:
      case _Phase.failed:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DjButton(
              'Try again',
              icon: Symbols.refresh_rounded,
              variant: BtnVariant.gold,
              onPressed: _open,
            ),
            const SizedBox(height: 8),
            DjButton(
              'Not now',
              variant: BtnVariant.secondaryDark,
              onPressed: () => Navigator.maybePop(context),
            ),
          ],
        );
      case _Phase.opening:
        return DjButton(
          'Take my photo',
          icon: Symbols.photo_camera_rounded,
          variant: BtnVariant.gold,
          onPressed: null,
        );
    }
  }
}

/// Look → Turn → Send, so the person always knows where they are.
class _StepRail extends StatelessWidget {
  const _StepRail({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    const labels = ['Look', 'Turn', 'Send'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 22,
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: i <= step ? DJ.gold : Colors.white.withValues(alpha: .18),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: i == step
                  ? DJ.gold
                  : i < step
                  ? DJ.gold.withValues(alpha: .2)
                  : Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (i < step) ...[
                  const Icon(Symbols.check_rounded, size: 14, color: DJ.gold),
                  const SizedBox(width: 4),
                ],
                Text(
                  labels[i],
                  style: dj(
                    12,
                    weight: 750,
                    color: i == step
                        ? DJ.ink
                        : i < step
                        ? DJ.gold
                        : DJ.cream.withValues(alpha: .6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A small head that turns left and right, so people copy it.
class _TurnHint extends StatelessWidget {
  const _TurnHint({required this.sway});
  final Animation<double> sway;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(999),
    ),
    child: AnimatedBuilder(
      animation: sway,
      builder: (_, _) {
        final t = Curves.easeInOut.transform(sway.value) * 2 - 1; // -1..1
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.arrow_back_rounded,
              size: 18,
              color: Colors.white.withValues(alpha: t < 0 ? 1 : .35),
            ),
            const SizedBox(width: 6),
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .002)
                ..rotateY(t * .6),
              child: const Icon(
                Symbols.face_rounded,
                size: 26,
                color: Colors.white,
                fill: 1,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Symbols.arrow_forward_rounded,
              size: 18,
              color: Colors.white.withValues(alpha: t > 0 ? 1 : .35),
            ),
          ],
        );
      },
    ),
  );
}

class _Dots extends StatelessWidget {
  const _Dots({required this.total, required this.done});
  final int total, done;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < total; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          width: i < done ? 22 : 10,
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: i < done
                ? const Color(0xFF34D399)
                : Colors.white.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
    ],
  );
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: DJ.gold),
        const SizedBox(width: 5),
        Text(label, style: dj(12, weight: 650, color: DJ.cream)),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: DJ.gold.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: DJ.gold.withValues(alpha: .35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Symbols.info_rounded, size: 17, color: DJ.gold),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            style: dj(13, weight: 600, color: DJ.cream, height: 1.35),
          ),
        ),
      ],
    ),
  );
}

class _Glow extends StatelessWidget {
  const _Glow();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(0, -.25),
        radius: .9,
        colors: [DJ.brandTeal.withValues(alpha: .28), Colors.transparent],
      ),
    ),
  );
}

/// The oval frame: a soft glow when waiting, filling up as the pictures are taken.
class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.progress, required this.glow});
  final Color color;
  final double progress, glow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    if (glow > 0) {
      canvas.drawOval(
        rect.inflate(2 + glow * 3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: .25 * (1 - glow)),
      );
    }
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = progress > 0 ? Colors.white.withValues(alpha: .18) : color,
    );
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0, 1),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.progress != progress || old.glow != glow;
}
