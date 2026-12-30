import 'dart:math' as math;
import 'dart:ui';

/// One face the phone's face detection saw, in the upright camera picture.
class FaceObs {
  const FaceObs(this.box, {this.yaw, this.roll, this.leftEye, this.rightEye});
  final Rect box;

  /// headEulerAngleY / Z in degrees (null when unknown).
  final double? yaw, roll;

  /// Eye-open probabilities 0–1 (null when unknown).
  final double? leftEye, rightEye;
}

/// What the person should fix before the photo is taken (T-154).
enum LookHint {
  ok,
  noFace,
  many,
  outside,
  far,
  close,
  turned,
  eyes,
  dark,
  bright,
}

String lookText(LookHint h) => switch (h) {
  LookHint.ok => 'Hold still…',
  LookHint.noFace => 'Move your face into the oval',
  LookHint.many => 'Make sure only you are in the picture',
  LookHint.outside => 'Move your face into the oval',
  LookHint.far => 'Hold the phone closer',
  LookHint.close => 'Hold the phone a little further away',
  LookHint.turned => 'Look straight at the camera',
  LookHint.eyes => 'Open your eyes',
  LookHint.dark => 'Find better light',
  LookHint.bright => 'Move out of direct sunlight',
};

/// The oval on screen, in the upright picture's coordinates: the preview fills an
/// oval of width:height [aspect] (cover), so the oval is the centred part of the picture
/// with that shape.
Rect ovalIn(Size image, {double aspect = 1 / 1.3}) {
  if (image.isEmpty) return Rect.zero;
  final w = image.width / image.height > aspect
      ? image.height * aspect
      : image.width;
  final h = w / aspect;
  return Rect.fromCenter(
    center: image.center(Offset.zero),
    width: w,
    height: h,
  );
}

/// Whether [box] lies inside the [oval] with 5% to spare: inside the oval's frame
/// inset by 5%, and the box's middle well inside the ellipse.
bool insideOval(Rect box, Rect oval) {
  final inner = oval.deflate(oval.shortestSide * .05);
  if (box.left < inner.left ||
      box.right > inner.right ||
      box.top < inner.top ||
      box.bottom > inner.bottom) {
    return false;
  }
  final c = box.center, o = oval.center;
  final dx = (c.dx - o.dx) / (oval.width / 2),
      dy = (c.dy - o.dy) / (oval.height / 2);
  return dx * dx + dy * dy <= .36; // the face's middle within 60% of the oval
}

/// The look checks, in the order people should fix them. [brightness] is the
/// average light of the face area 0–255 (null when unknown: not checked).
LookHint judgeLook(List<FaceObs> faces, Size image, {double? brightness}) {
  if (faces.isEmpty) return LookHint.noFace;
  if (faces.length > 1) return LookHint.many;
  final f = faces.single, oval = ovalIn(image);
  final w = f.box.width / oval.width;
  if (w < .45) return LookHint.far;
  if (w > .95) return LookHint.close;
  if (!insideOval(f.box, oval)) return LookHint.outside;
  if ((f.yaw ?? 0).abs() > 12 || (f.roll ?? 0).abs() > 12)
    return LookHint.turned;
  if ((f.leftEye ?? 1) < .5 || (f.rightEye ?? 1) < .5) return LookHint.eyes;
  if (brightness != null && brightness < 50) return LookHint.dark;
  if (brightness != null && brightness > 225) return LookHint.bright;
  return LookHint.ok;
}

/// The turning pictures: one side (about 20°), back to the middle, the other side,
/// back to the middle: 4 pictures. Either side may come first. Pictures are only
/// taken while exactly one face is wholly inside the oval; leaving it pauses the
/// turn, which then carries on from where it stopped.
enum TurnStep { firstSide, middle1, otherSide, middle2, done }

class TurnTracker {
  static const side = 20.0, middle = 8.0;
  TurnStep step = TurnStep.firstSide;

  /// The sign of the first side turned (+1 / −1); 0 until then.
  int firstSign = 0;

  /// Paused because the face left the oval (or more than one face).
  bool paused = false;

  int get taken => switch (step) {
    TurnStep.firstSide => 0,
    TurnStep.middle1 => 1,
    TurnStep.otherSide => 2,
    TurnStep.middle2 => 3,
    TurnStep.done => 4,
  };

  /// Which way to turn now: +1 left, −1 right (headEulerAngleY sign), 0 = to the middle.
  int get want => switch (step) {
    TurnStep.firstSide => firstSign == 0 ? 1 : firstSign,
    TurnStep.otherSide => -firstSign,
    _ => 0,
  };

  /// Feeds one look at the face; true when a picture should be taken now.
  bool see({required double? yaw, required bool oneFaceInside}) {
    if (step == TurnStep.done) return false;
    if (!oneFaceInside || yaw == null) {
      paused = true;
      return false;
    }
    paused = false;
    switch (step) {
      case TurnStep.firstSide:
        if (yaw.abs() >= side) {
          firstSign = yaw > 0 ? 1 : -1;
          step = TurnStep.middle1;
          return true;
        }
      case TurnStep.middle1:
        if (yaw.abs() <= middle) {
          step = TurnStep.otherSide;
          return true;
        }
      case TurnStep.otherSide:
        if (yaw * -firstSign >= side) {
          step = TurnStep.middle2;
          return true;
        }
      case TurnStep.middle2:
        if (yaw.abs() <= middle) {
          step = TurnStep.done;
          return true;
        }
      case TurnStep.done:
        break;
    }
    return false;
  }

  /// A picture couldn't be taken: ask for the same position again.
  void undo() {
    step = switch (step) {
      TurnStep.middle1 => TurnStep.firstSide,
      TurnStep.otherSide => TurnStep.middle1,
      TurnStep.middle2 => TurnStep.otherSide,
      TurnStep.done => TurnStep.middle2,
      TurnStep.firstSide => TurnStep.firstSide,
    };
    if (step == TurnStep.firstSide) firstSign = 0;
  }

  void reset() {
    step = TurnStep.firstSide;
    firstSign = 0;
    paused = false;
  }
}

/// A saved picture "caught the face": exactly one face, not cut off by the picture's
/// edge, and not tiny.
bool caughtFace(List<Rect> faces, Size image) {
  if (faces.length != 1 || image.isEmpty) return false;
  final b = faces.single;
  final m = math.min(image.width, image.height) * .01;
  final inside =
      b.left >= -m &&
      b.top >= -m &&
      b.right <= image.width + m &&
      b.bottom <= image.height + m;
  return inside && b.width >= image.width * .15;
}
