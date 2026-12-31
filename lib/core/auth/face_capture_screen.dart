import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/auth/face_guide.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// One face check try: a clear selfie plus the frames taken while the head turns.
class FaceCapture {
  const FaceCapture(this.selfie, this.frames);
  final Uint8List selfie;
  final List<Uint8List> frames;
}

typedef FaceCaptureLauncher = Future<FaceCapture?> Function(
  BuildContext context,
);

/// Opens our own front camera. Returns null when the person closes it.
Future<FaceCapture?> openFaceCapture(BuildContext context) async {
  final shot = await _pushFaceCapture(context);
  if (shot == null || kIsWeb || !Platform.isIOS) return shot;
  return FaceCapture(await _plainJpeg(shot.selfie), [
    for (final f in shot.frames) await _plainJpeg(f),
  ]);
}

/// iPhone camera files keep the picture on its side with a rotation tag, plus Apple
/// colour and camera data. The server gets ordinary upright JPEGs instead, as from
/// Android. If that can't be done, the picture goes as it is.
Future<Uint8List> _plainJpeg(Uint8List jpg) async {
  try {
    final out = await const MethodChannel('djobs/face_ml')
        .invokeMethod<Uint8List>('plainJpeg', jpg)
        .timeout(const Duration(seconds: 8));
    return out == null || out.isEmpty ? jpg : out;
  } catch (_) {
    return jpg;
  }
}

Future<FaceCapture?> _pushFaceCapture(BuildContext context) =>
    Navigator.of(context).push<FaceCapture>(
      PageRouteBuilder(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => const FaceCaptureScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(
              begin: .96,
              end: 1.0,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );

enum _Phase {
  opening,
  denied,
  failed,
  ready,
  countdown,
  turning,
  checking,
  review,
}

/// A saved picture after the last check: where its face is (fractions of the picture).
class _Shot {
  _Shot(this.bytes);
  final Uint8List bytes;
  Rect? face;
}

/// Front camera with the phone's own face detection (T-154):
/// Look (the photo is taken by itself once one clear face is in the oval) →
/// Turn (pictures taken by themselves at each side and back in the middle) →
/// Send (every saved picture is checked again first). If face detection can't run
/// on a phone, it falls back to the button and timed pictures.
class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key});

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _frameCount = 4; // the server takes up to 8
  static const _frameEvery = Duration(milliseconds: 550); // fallback timing
  static const _maxFrame = 2 * 1024 * 1024;
  static const _maxSelfie = 5 * 1024 * 1024;
  static const _hold = Duration(seconds: 1);
  static const _turnLimit = Duration(seconds: 15);
  static const _bg = Color(0xFF061720);

  CameraController? _camera;
  _Phase _phase = _Phase.opening;
  String? _problem;
  int _count = 3;
  int _got = 0;
  int _run = 0; // bumps to cancel a capture in progress
  bool _flash = false;
  _Shot? _selfie;
  List<_Shot> _frames = [];

  // Face detection.
  FaceDetector? _detector;
  bool _ml = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  int _mlErrors = 0;
  bool _detecting = false, _taking = false;
  DateTime _lastLook = DateTime.fromMillisecondsSinceEpoch(0);
  LookHint _hint = LookHint.noFace;
  DateTime? _goodSince;
  double _holdDone = 0;
  final _turn = TurnTracker();
  DateTime? _turnStart;
  bool _turnSlow = false;
  Timer? _turnTimer;

  /// The last check found a picture without a clear face: which step to go back to.
  int? _badStep;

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
    unawaited(_prepare());
  }

  /// On iPhone, face detection is used only when the app carries ML Kit's face
  /// models (a missing bundle would crash natively, which Dart can't catch);
  /// otherwise the button and timed pictures are used.
  static const _faceMl = MethodChannel('djobs/face_ml');
  static Future<bool> _modelsReady() async {
    if (!Platform.isIOS) return true;
    try {
      return await _faceMl
              .invokeMethod<bool>('ready')
              .timeout(const Duration(seconds: 3)) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _prepare() async {
    if (_ml && !await _modelsReady()) _ml = false;
    if (!mounted) return;
    if (_ml) {
      try {
        _detector = FaceDetector(
          options: FaceDetectorOptions(
            enableClassification: true,
            enableLandmarks: true,
            performanceMode: FaceDetectorMode.fast,
            minFaceSize: .15,
          ),
        );
      } catch (_) {
        _ml = false;
      }
    }
    await _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _run++;
    _turnTimer?.cancel();
    _sway.dispose();
    _breathe.dispose();
    final c = _camera;
    _camera = null;
    unawaited(_release(c));
    unawaited(_detector?.close().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> _release(CameraController? c) async {
    if (c == null) return;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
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
      unawaited(_release(c));
      _sway.stop();
      _turnTimer?.cancel();
      if (mounted && _phase != _Phase.review && _phase != _Phase.checking) {
        setState(() {
          _phase = _Phase.opening;
          _got = 0;
          _goodSince = null;
          _holdDone = 0;
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        _camera == null &&
        _phase != _Phase.review &&
        _phase != _Phase.checking) {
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
        // The live frames face detection reads; the photos are JPEG either way.
        imageFormatGroup: !_ml
            ? ImageFormatGroup.jpeg
            : Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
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
        if (_camera != c) await _release(c);
        return;
      }
      setState(() {
        _phase =
            _turnStart != null &&
                _selfie != null &&
                _frames.length < _frameCount &&
                _ml
            ? _Phase.turning
            : _Phase.ready;
        _goodSince = null;
        _holdDone = 0;
      });
      await _startStream();
    } on CameraException catch (e) {
      if (_camera == c) _camera = null;
      unawaited(_release(c));
      if (!_alive(run)) return;
      final code = e.code.toLowerCase();
      final denied =
          code.contains('denied') ||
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
      unawaited(_release(c));
      if (!_alive(run)) return;
      setState(() {
        _phase = _Phase.failed;
        _problem = 'The camera could not start. Please try again.';
      });
    }
  }

  // ───── face detection on the live camera ─────

  Future<void> _startStream() async {
    final c = _camera;
    if (!_ml ||
        _detector == null ||
        c == null ||
        !c.value.isInitialized ||
        c.value.isStreamingImages)
      return;
    try {
      await c.startImageStream(_onFrame);
    } catch (_) {
      _fallBack();
    }
  }

  Future<void> _stopStream() async {
    final c = _camera;
    try {
      if (c != null && c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
  }

  /// Face detection can't run on this phone: the button and timed pictures, as before.
  void _fallBack() {
    if (!_ml) return;
    _ml = false;
    unawaited(_stopStream());
    if (!mounted) return;
    setState(() {
      _goodSince = null;
      _holdDone = 0;
      if (_phase == _Phase.turning) {
        _phase = _Phase.ready;
        _selfie = null;
        _frames = [];
        _got = 0;
      }
    });
  }

  void _onFrame(CameraImage img) {
    if (_detecting || _taking || !mounted) return;
    if (_phase != _Phase.ready && _phase != _Phase.turning) return;
    final now = DateTime.now();
    if (now.difference(_lastLook) < const Duration(milliseconds: 110)) return;
    _lastLook = now;
    _detecting = true;
    unawaited(_look(img).whenComplete(() => _detecting = false));
  }

  /// Portrait only, so the device adds nothing; the front camera's sensor turn is it
  /// (Android). iPhone frames are upright already.
  FrameView get _view => FrameView(
    ios: Platform.isIOS,
    sensor: _camera?.description.sensorOrientation ?? 0,
  );

  InputImage? _input(CameraImage img) {
    final format = InputImageFormatValue.fromRawValue(img.format.raw);
    if (format == null || img.planes.isEmpty) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    final plane = img.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(img.width.toDouble(), img.height.toDouble()),
        rotation:
            InputImageRotationValue.fromRawValue(_view.rotation) ??
            InputImageRotation.rotation0deg,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  /// Average light (0–255) of the middle of the frame, where the face is.
  static double? _light(CameraImage img) {
    try {
      final p = img.planes.first, b = p.bytes, row = p.bytesPerRow;
      final bgra = img.format.group == ImageFormatGroup.bgra8888;
      final x0 = img.width * 3 ~/ 10, x1 = img.width * 7 ~/ 10;
      final y0 = img.height * 3 ~/ 10, y1 = img.height * 7 ~/ 10;
      var sum = 0.0, n = 0;
      for (var y = y0; y < y1; y += 8) {
        for (var x = x0; x < x1; x += 8) {
          if (bgra) {
            final i = y * row + x * 4;
            if (i + 2 >= b.length) continue;
            sum += .114 * b[i] + .587 * b[i + 1] + .299 * b[i + 2];
          } else {
            final i = y * row + x;
            if (i >= b.length) continue;
            sum += b[i];
          }
          n++;
        }
      }
      return n == 0 ? null : sum / n;
    } catch (_) {
      return null;
    }
  }

  Future<void> _look(CameraImage img) async {
    final input = _input(img);
    final detector = _detector;
    if (input == null || detector == null) {
      if (++_mlErrors > 5) _fallBack();
      return;
    }
    List<Face> faces;
    try {
      faces = await detector.processImage(input);
      _mlErrors = 0;
    } catch (_) {
      if (++_mlErrors > 5) _fallBack();
      return;
    }
    if (!mounted) return;
    final view = _view;
    final size = view.upright(img.width, img.height);
    final seen = [
      for (final f in faces)
        FaceObs(
          f.boundingBox,
          yaw: view.yaw(f.headEulerAngleY),
          roll: f.headEulerAngleZ,
          leftEye: f.leftEyeOpenProbability,
          rightEye: f.rightEyeOpenProbability,
        ),
    ];

    if (_phase == _Phase.ready) {
      final hint = judgeLook(seen, size, brightness: _light(img));
      final now = DateTime.now();
      if (hint == LookHint.ok) {
        _goodSince ??= now;
      } else {
        _goodSince = null;
      }
      final done = _goodSince == null
          ? 0.0
          : (now.difference(_goodSince!).inMilliseconds / _hold.inMilliseconds)
                .clamp(0.0, 1.0);
      if (hint != _hint || (done - _holdDone).abs() > .04) {
        if (hint == LookHint.ok && _hint != LookHint.ok)
          unawaited(HapticFeedback.selectionClick());
        setState(() {
          _hint = hint;
          _holdDone = done;
        });
      }
      if (done >= 1 && !_taking) unawaited(_takeSelfie());
    } else if (_phase == _Phase.turning) {
      final oval = ovalIn(size);
      final one =
          seen.length == 1 &&
          insideOval(seen.single.box, oval) &&
          seen.single.box.width >= oval.width * .3;
      final wasPaused = _turn.paused;
      final take = _turn.see(
        yaw: seen.length == 1 ? seen.single.yaw : null,
        oneFaceInside: one,
      );
      if (take) {
        unawaited(_takeFrame());
      } else if (wasPaused != _turn.paused) {
        if (_turn.paused) unawaited(HapticFeedback.heavyImpact());
        setState(() {});
      }
    }
  }

  /// A JPEG from the camera; while frames are streaming, retried after pausing them
  /// on phones that can't do both at once.
  Future<Uint8List?> _shot(CameraController c) async {
    if (!c.value.isInitialized || c.value.isTakingPicture) return null;
    Future<Uint8List?> take() async {
      final x = await c.takePicture();
      final bytes = await x.readAsBytes();
      try {
        if (x.path.isNotEmpty) File(x.path).deleteSync();
      } on FileSystemException {
        // Already gone.
      }
      return bytes;
    }

    try {
      return await take();
    } on CameraException {
      if (!c.value.isStreamingImages) return null;
      try {
        await c.stopImageStream();
        final bytes = await take();
        await _startStream();
        return bytes;
      } catch (_) {
        unawaited(_startStream());
        return null;
      }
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

  /// The photo, by itself, once one clear face has stayed in the oval for a second.
  Future<void> _takeSelfie() async {
    final c = _camera;
    if (c == null || _taking || _phase != _Phase.ready) return;
    final run = _run;
    _taking = true;
    try {
      final selfie = await _shot(c);
      if (!_alive(run)) return;
      if (selfie == null)
        return _retry('The photo did not work. Please try again.');
      if (selfie.length > _maxSelfie)
        return _retry('The photo was too large. Please try again.');
      _blink();
      unawaited(HapticFeedback.lightImpact());
      _turn.reset();
      _turnTimer?.cancel();
      setState(() {
        _selfie = _Shot(selfie);
        _frames = [];
        _got = 0;
        _problem = null;
        _badStep = null;
        _phase = _Phase.turning;
        _turnStart = DateTime.now();
        _turnSlow = false;
      });
      _turnTimer = Timer(_turnLimit, () {
        if (mounted && _phase == _Phase.turning)
          setState(() => _turnSlow = true);
      });
    } finally {
      _taking = false;
      _goodSince = null;
      _holdDone = 0;
    }
  }

  /// A turning picture, by itself, at each side and back in the middle.
  Future<void> _takeFrame() async {
    final c = _camera;
    if (c == null || _taking) {
      _turn.undo();
      return;
    }
    final run = _run;
    _taking = true;
    try {
      final f = await _shot(c);
      if (!_alive(run)) return;
      if (f == null || f.length > _maxFrame) {
        _turn.undo(); // the same position again
        return;
      }
      unawaited(HapticFeedback.selectionClick());
      setState(() {
        _frames = [..._frames, _Shot(f)];
        _got = _frames.length;
      });
      if (_turn.step == TurnStep.done) await _checkAll();
    } finally {
      _taking = false;
    }
  }

  /// "Start again" after 15 seconds without finishing the turn: from the first side.
  void _restartTurn() {
    _turn.reset();
    _turnTimer?.cancel();
    setState(() {
      _frames = [];
      _got = 0;
      _turnSlow = false;
      _turnStart = DateTime.now();
    });
    _turnTimer = Timer(_turnLimit, () {
      if (mounted && _phase == _Phase.turning) setState(() => _turnSlow = true);
    });
  }

  /// Send (last check): face detection once more on the saved photo and every
  /// turning picture. A picture without one whole face goes back to its step.
  Future<void> _checkAll() async {
    final run = ++_run;
    _turnTimer?.cancel();
    await _stopStream();
    if (!_alive(run)) return;
    setState(() => _phase = _Phase.checking);
    final selfie = _selfie;
    if (selfie == null) return _retry('Please take your photo again.');
    final selfieOk = await _caught(selfie);
    if (!_alive(run)) return;
    var framesOk = true;
    for (final f in _frames) {
      if (!await _caught(f)) framesOk = false;
      if (!_alive(run)) return;
    }
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _badStep = !selfieOk ? 0 : (framesOk ? null : 1);
      _phase = _Phase.review;
    });
  }

  /// Whether a saved JPEG caught one whole face; remembers where, for the small
  /// preview. If the check itself can't run, the picture is let through (the
  /// server answers with a retake if it's poor).
  Future<bool> _caught(_Shot s) async {
    final detector = _detector;
    if (!_ml || detector == null) return true;
    try {
      final codec = await ui.instantiateImageCodec(s.bytes, targetWidth: 480);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width, h = image.height;
      image.dispose();
      codec.dispose();
      if (data == null) return true;
      final faces = await detector.processImage(
        InputImage.fromBitmap(
          bitmap: data.buffer.asUint8List(),
          width: w,
          height: h,
        ),
      );
      final boxes = [for (final f in faces) f.boundingBox];
      final size = Size(w.toDouble(), h.toDouble());
      final ok = caughtFace(boxes, size);
      if (ok) {
        final b = boxes.single;
        s.face = Rect.fromLTRB(
          b.left / w,
          b.top / h,
          b.right / w,
          b.bottom / h,
        );
      }
      return ok;
    } catch (_) {
      return true;
    }
  }

  // ───── without face detection (fallback): the button and timed pictures ─────

  Future<void> _go() async {
    final c = _camera;
    if (c == null || !c.value.isInitialized || _phase != _Phase.ready) return;
    if (_ml) {
      // The button is the backup when the photo isn't taken by itself.
      if (_hint == LookHint.ok) unawaited(_takeSelfie());
      return;
    }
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
    final selfie = await _shot(c);
    if (!_alive(run)) return;
    if (selfie == null)
      return _retry('The photo did not work. Please try again.');
    if (selfie.length > _maxSelfie)
      return _retry('The photo was too large. Please try again.');
    final light = await _brightness(selfie);
    if (!_alive(run)) return;
    if (light != null && light < .06) {
      return _retry(
        'It’s too dark, or something is covering the camera. Face a light and try again.',
      );
    }
    if (light != null && light > .97) {
      return _retry(
        'It’s too bright. Move away from strong light behind or in front of you.',
      );
    }
    _blink();
    unawaited(HapticFeedback.lightImpact());
    setState(() => _phase = _Phase.turning);
    _sway.repeat(reverse: true);
    final frames = <_Shot>[];
    final clock = Stopwatch()..start();
    for (var i = 0; i < _frameCount; i++) {
      final wait = _frameEvery * (i + 1) - clock.elapsed;
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!_alive(run)) return;
      final f = await _shot(c);
      if (!_alive(run)) return;
      if (f != null && f.length <= _maxFrame) {
        frames.add(_Shot(f));
        unawaited(HapticFeedback.selectionClick());
        setState(() => _got = frames.length);
      }
    }
    _sway.stop();
    if (frames.length < 2) {
      return _retry(
        'We could not take the turning pictures. Please try again.',
      );
    }
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _selfie = _Shot(selfie);
      _frames = frames;
      _badStep = null;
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
        sum +=
            .299 * data.getUint8(i) +
            .587 * data.getUint8(i + 1) +
            .114 * data.getUint8(i + 2);
      }
      return sum / (data.lengthInBytes ~/ 4) / 255;
    } catch (_) {
      return null;
    }
  }

  void _retry(String message) {
    _sway.stop();
    _turnTimer?.cancel();
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _phase = _camera == null ? _Phase.opening : _Phase.ready;
      _problem = message;
      _got = 0;
      _selfie = null;
      _frames = [];
      _turnStart = null;
      _goodSince = null;
      _holdDone = 0;
    });
    if (_camera == null) {
      unawaited(_open());
    } else {
      unawaited(_startStream());
    }
  }

  /// Back while counting or turning stops the capture instead of leaving.
  void _stop() {
    _run++;
    _sway.stop();
    _turnTimer?.cancel();
    _turn.reset();
    setState(() {
      _phase = _camera == null ? _Phase.opening : _Phase.ready;
      _got = 0;
      _selfie = null;
      _frames = [];
      _turnStart = null;
      _goodSince = null;
      _holdDone = 0;
    });
    if (_camera == null) {
      unawaited(_open());
    } else {
      unawaited(_startStream());
    }
  }

  /// "Take again": all of it, or only the turning pictures when only those failed.
  void _again({bool turnOnly = false}) {
    _run++;
    _turn.reset();
    _turnTimer?.cancel();
    final keepSelfie = turnOnly && _selfie != null && _ml;
    setState(() {
      if (!keepSelfie) _selfie = null;
      _frames = [];
      _problem = null;
      _badStep = null;
      _got = 0;
      _goodSince = null;
      _holdDone = 0;
      _turnSlow = false;
      _turnStart = keepSelfie ? DateTime.now() : null;
      _phase = _camera?.value.isInitialized != true
          ? _Phase.opening
          : keepSelfie
          ? _Phase.turning
          : _Phase.ready;
    });
    if (keepSelfie) {
      _turnTimer = Timer(_turnLimit, () {
        if (mounted && _phase == _Phase.turning)
          setState(() => _turnSlow = true);
      });
    }
    if (_camera == null) {
      unawaited(_open());
    } else {
      unawaited(_startStream());
    }
  }

  bool get _busy =>
      _phase == _Phase.countdown ||
      _phase == _Phase.turning ||
      _phase == _Phase.checking;

  int get _step => switch (_phase) {
    _Phase.turning => 1,
    _Phase.checking || _Phase.review => 2,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy && _phase != _Phase.checking) _stop();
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
          onPressed: _phase == _Phase.checking
              ? null
              : (_busy ? _stop : () => Navigator.maybePop(context)),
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

  Color get _ringColor => switch (_phase) {
    _Phase.countdown => DJ.gold,
    _Phase.ready when _ml =>
      _hint == LookHint.ok ? const Color(0xFF34D399) : DJ.gold,
    _Phase.turning =>
      _turn.paused && _ml ? const Color(0xFFF87171) : const Color(0xFF34D399),
    _Phase.checking => DJ.gold,
    _Phase.review =>
      _badStep == null ? const Color(0xFF34D399) : const Color(0xFFF87171),
    _Phase.denied || _Phase.failed => const Color(0xFFF87171),
    _ => DJ.cream.withValues(alpha: .7),
  };

  double get _ringProgress => switch (_phase) {
    _Phase.ready when _ml => _holdDone,
    _Phase.turning => _got / _frameCount,
    _Phase.checking || _Phase.review => 1,
    _ => 0,
  };

  Widget _stage() => LayoutBuilder(
    builder: (context, box) {
      final w = math.min(box.maxWidth * .74, 300.0);
      final h = math.min(w * 1.3, box.maxHeight * .94);
      final ow = math.min(w, h / 1.3);
      final oh = ow * 1.3;
      final c = _camera;
      final live = c != null && c.value.isInitialized;
      Widget inside;
      if ((_phase == _Phase.review || _phase == _Phase.checking) &&
          _selfie != null) {
        inside = Image.memory(
          _selfie!.bytes,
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
            final pulse =
                _phase == _Phase.ready && (!_ml || _hint != LookHint.ok)
                ? _breathe.value
                : 0.0;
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
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: _ringProgress),
                      duration: const Duration(milliseconds: 180),
                      builder: (_, p, _) => CustomPaint(
                        painter: _RingPainter(
                          color: _ringColor,
                          progress: p,
                          glow: pulse,
                        ),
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
                  if (_phase == _Phase.turning && !_ml)
                    Positioned(bottom: 26, child: _TurnHint(sway: _sway)),
                  if (_phase == _Phase.turning && _ml)
                    Positioned(
                      bottom: 24,
                      child: _TurnArrow(want: _turn.want, paused: _turn.paused),
                    ),
                  if (_phase == _Phase.checking)
                    const SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Colors.white,
                      ),
                    ),
                  if (_phase == _Phase.review)
                    Positioned(
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _badStep == null
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _badStep == null
                              ? Symbols.check_rounded
                              : Symbols.priority_high_rounded,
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

  String get _turnTitle => switch (_turn.want) {
    1 => 'Turn your head slowly to the left',
    -1 => 'Now turn slowly to the right',
    _ => 'Now back to the middle',
  };

  Widget _words() {
    final (String title, String sub) = switch (_phase) {
      _Phase.opening => ('Opening the camera…', 'One moment.'),
      _Phase.denied => (
        'Allow the camera',
        'Tap “Try again” and choose Allow. If nothing shows, open Settings › Apps › D-JOBS › Permissions › Camera.',
      ),
      _Phase.failed => ('Camera problem', _problem ?? 'Please try again.'),
      _Phase.ready when _ml => (
        _hint == LookHint.ok ? 'Hold still…' : 'Put your face inside the oval',
        _hint == LookHint.ok
            ? 'Your photo is taken by itself.'
            : 'Look straight at the camera, in good light.',
      ),
      _Phase.ready => (
        'Put your face inside the oval',
        'Look straight at the camera, then tap the button.',
      ),
      _Phase.countdown => ('Hold still…', 'Look straight at the camera.'),
      _Phase.turning when _ml => (
        _turnTitle,
        'Keep your whole face inside the oval. Pictures are taken by themselves.',
      ),
      _Phase.turning => (
        'Slowly turn your head',
        'A little to the left, then a little to the right.',
      ),
      _Phase.checking => (
        'Checking your pictures…',
        'Making sure each one caught your face.',
      ),
      _Phase.review =>
        _badStep != null
            ? (
                'One picture did not catch your face',
                'Take it again: keep your whole face inside the oval, in good light.',
              )
            : (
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
          key: ValueKey(
            '$_phase$_problem${_turn.want}$_badStep${_hint == LookHint.ok}',
          ),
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
              ] else if (_ml) ...[
                const SizedBox(height: 12),
                _HintPill(hint: _hint),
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
              if (_ml && _turn.paused) ...[
                const SizedBox(height: 10),
                const _Note('Keep your face inside the oval while you turn'),
              ] else if (_ml && _turnSlow) ...[
                const SizedBox(height: 10),
                const _Note(
                  'Taking a while? Turn slowly to each side, then tap Start again if you need to.',
                ),
              ],
            ],
            if (_phase == _Phase.review) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in [?_selfie, ..._frames.take(_frameCount)])
                    _FaceThumb(shot: s, checked: _ml),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      'Photo + ${_frames.length} turning pictures',
                      style: dj(
                        12.5,
                        weight: 650,
                        color: _badStep == null
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFFFCA5A5),
                      ),
                    ),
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
          _ml && _hint != LookHint.ok ? lookText(_hint) : 'Take my photo',
          icon: Symbols.photo_camera_rounded,
          variant: BtnVariant.gold,
          onPressed: _ml && _hint != LookHint.ok ? null : _go,
        );
      case _Phase.countdown:
        return DjButton(
          'Stop',
          variant: BtnVariant.secondaryDark,
          onPressed: _stop,
        );
      case _Phase.turning:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_ml && _turnSlow) ...[
              DjButton(
                'Start again',
                icon: Symbols.refresh_rounded,
                variant: BtnVariant.gold,
                onPressed: _restartTurn,
              ),
              const SizedBox(height: 8),
            ],
            DjButton(
              'Stop',
              variant: BtnVariant.secondaryDark,
              onPressed: _stop,
            ),
          ],
        );
      case _Phase.checking:
        return DjButton(
          'Checking…',
          variant: BtnVariant.gold,
          loading: true,
          onPressed: null,
        );
      case _Phase.review:
        if (_badStep != null) {
          return DjButton(
            'Take again',
            icon: Symbols.refresh_rounded,
            variant: BtnVariant.gold,
            onPressed: () => _again(turnOnly: _badStep == 1),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DjButton(
              'Send my face check',
              icon: Symbols.send_rounded,
              variant: BtnVariant.gold,
              onPressed: () => Navigator.pop(
                context,
                FaceCapture(
                  _selfie!.bytes,
                  List.unmodifiable([for (final f in _frames) f.bytes]),
                ),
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

/// What to fix, live, with a matching icon.
class _HintPill extends StatelessWidget {
  const _HintPill({required this.hint});
  final LookHint hint;

  IconData get _icon => switch (hint) {
    LookHint.ok => Symbols.check_circle_rounded,
    LookHint.many => Symbols.group_off_rounded,
    LookHint.far => Symbols.zoom_in_rounded,
    LookHint.close => Symbols.zoom_out_rounded,
    LookHint.turned => Symbols.center_focus_strong_rounded,
    LookHint.eyes => Symbols.visibility_rounded,
    LookHint.dark => Symbols.light_mode_rounded,
    LookHint.bright => Symbols.wb_sunny_rounded,
    _ => Symbols.face_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final ok = hint == LookHint.ok;
    final tone = ok ? const Color(0xFF34D399) : DJ.gold;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (w, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: .92, end: 1.0).animate(a),
          child: w,
        ),
      ),
      child: Container(
        key: ValueKey(hint),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tone.withValues(alpha: .45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon, size: 18, color: tone, fill: 1),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                ok ? 'Perfect, hold still' : lookText(hint),
                style: dj(13.5, weight: 700, color: DJ.cream),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A big arrow showing which way to turn (the preview is a mirror, so "left" points left).
class _TurnArrow extends StatefulWidget {
  const _TurnArrow({required this.want, required this.paused});
  final int want;
  final bool paused;
  @override
  State<_TurnArrow> createState() => _TurnArrowState();
}

class _TurnArrowState extends State<_TurnArrow>
    with SingleTickerProviderStateMixin {
  late final _nudge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _nudge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.want;
    final icon = widget.paused
        ? Symbols.center_focus_weak_rounded
        : w > 0
        ? Symbols.arrow_back_rounded
        : w < 0
        ? Symbols.arrow_forward_rounded
        : Symbols.radio_button_checked_rounded;
    return AnimatedBuilder(
      animation: _nudge,
      builder: (_, c) {
        final dx = widget.paused || w == 0
            ? 0.0
            : (w > 0 ? -1 : 1) * 8 * Curves.easeInOut.transform(_nudge.value);
        return Transform.translate(offset: Offset(dx, 0), child: c);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: (widget.paused ? const Color(0xFFEF4444) : Colors.black)
              .withValues(alpha: .5),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 30, color: Colors.white, weight: 700),
      ),
    );
  }
}

/// A small preview showing the face crop, so the person sees each picture caught it.
class _FaceThumb extends StatelessWidget {
  const _FaceThumb({required this.shot, required this.checked});
  final _Shot shot;
  final bool checked;

  @override
  Widget build(BuildContext context) {
    final f = shot.face;
    final missed = checked && f == null;
    Widget img = Image.memory(
      shot.bytes,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      cacheWidth: 240,
    );
    if (f != null && !f.isEmpty) {
      // Zoom in so the face fills the little frame.
      final scale = (1 / math.max(f.width, f.height * 40 / 52)).clamp(1.0, 4.0);
      final c = f.center;
      img = ClipRect(
        child: Transform.scale(
          scale: scale,
          alignment: Alignment(c.dx * 2 - 1, c.dy * 2 - 1),
          child: img,
        ),
      );
    }
    return Container(
      width: 40,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: missed
              ? const Color(0xFFF87171)
              : const Color(0xFF34D399).withValues(alpha: checked ? .9 : 0),
          width: 2,
        ),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(8), child: img),
    );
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
  _RingPainter({
    required this.color,
    required this.progress,
    required this.glow,
  });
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
