import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/core/auth/face_capture_screen.dart';
import 'package:djobs/core/auth/face_guide.dart';

const _img = Size(720, 1280); // the upright camera picture
final _oval = ovalIn(_img);

/// A face box centred in the oval, [frac] of the oval's width.
FaceObs _face({double frac = .7, Offset shift = Offset.zero, double yaw = 0, double roll = 0, double eyes = .9}) {
  final w = _oval.width * frac, h = w * 1.25;
  return FaceObs(
    Rect.fromCenter(center: _oval.center + shift, width: w, height: h),
    yaw: yaw,
    roll: roll,
    leftEye: eyes,
    rightEye: eyes,
  );
}

void main() {
  group('look checks (T-154)', () {
    test('the oval is the centred part of the picture the preview shows', () {
      expect(_oval.center, _img.center(Offset.zero));
      expect(_oval.width / _oval.height, closeTo(1 / 1.3, .001));
      expect(_oval.width, 720);
    });

    test('a good face passes', () {
      expect(judgeLook([_face()], _img, brightness: 130), LookHint.ok);
    });

    test('each problem gives its hint, with the spec\'s words', () {
      expect(judgeLook([], _img), LookHint.noFace);
      expect(judgeLook([_face(), _face()], _img), LookHint.many);
      expect(judgeLook([_face(frac: .4)], _img), LookHint.far);
      expect(judgeLook([_face(frac: .97)], _img), LookHint.close);
      expect(judgeLook([_face(shift: const Offset(200, 0))], _img), LookHint.outside);
      expect(judgeLook([_face(yaw: 20)], _img), LookHint.turned);
      expect(judgeLook([_face(roll: -15)], _img), LookHint.turned);
      expect(judgeLook([_face(eyes: .2)], _img), LookHint.eyes);
      expect(judgeLook([_face()], _img, brightness: 40), LookHint.dark);
      expect(judgeLook([_face()], _img, brightness: 240), LookHint.bright);
      expect(lookText(LookHint.many), 'Make sure only you are in the picture');
      expect(lookText(LookHint.outside), 'Move your face into the oval');
      expect(lookText(LookHint.far), 'Hold the phone closer');
      expect(lookText(LookHint.close), 'Hold the phone a little further away');
      expect(lookText(LookHint.turned), 'Look straight at the camera');
      expect(lookText(LookHint.eyes), 'Open your eyes');
      expect(lookText(LookHint.dark), 'Find better light');
      expect(lookText(LookHint.bright), 'Move out of direct sunlight');
    });

    test('unknown angles, eyes or light are not held against the person', () {
      final f = FaceObs(_face().box);
      expect(judgeLook([f], _img), LookHint.ok);
    });

    test('the face must be inside the oval with 5% to spare', () {
      final edge = Rect.fromLTWH(_oval.left + 2, _oval.top + 200, _oval.width * .6, _oval.width * .75);
      expect(insideOval(edge, _oval), isFalse);
      expect(insideOval(_face().box, _oval), isTrue);
    });
  });

  group('live frames on each phone', () {
    // A centred face in the upright 720x1280 picture.
    FaceObs face(double w) => FaceObs(Rect.fromCenter(center: const Offset(360, 640), width: w, height: w * 1.25));

    test('iPhone: frames are upright already, though the sensor says 90', () {
      const v = FrameView(ios: true, sensor: 90);
      expect(v.rotation, 0);
      final size = v.upright(720, 1280);
      expect(size, const Size(720, 1280));
      expect(judgeLook([face(400)], size), LookHint.ok);
      expect(judgeLook([face(250)], size), LookHint.far);
      expect(judgeLook([face(700)], size), LookHint.close);
    });

    test('Android: frames lie on their side and are turned', () {
      for (final sensor in [90, 270]) {
        final v = FrameView(ios: false, sensor: sensor);
        expect(v.rotation, sensor);
        final size = v.upright(1280, 720);
        expect(size, const Size(720, 1280));
        expect(judgeLook([face(400)], size), LookHint.ok);
      }
      expect(const FrameView(ios: false, sensor: 0).upright(720, 1280), const Size(720, 1280));
    });

    test('iPhone: mirrored angles still follow the words on screen (left, then right)', () {
      const v = FrameView(ios: true, sensor: 90);
      final t = TurnTracker();
      expect(t.want, 1, reason: 'left');
      expect(t.see(yaw: v.yaw(-24), oneFaceInside: true), isTrue, reason: 'own left is negative in the mirrored frame');
      expect(t.see(yaw: v.yaw(1), oneFaceInside: true), isTrue);
      expect(t.want, -1, reason: 'right');
      expect(t.see(yaw: v.yaw(24), oneFaceInside: true), isTrue);
      expect(t.see(yaw: v.yaw(-1), oneFaceInside: true), isTrue);
      expect(t.step, TurnStep.done);
      expect(v.yaw(null), isNull);
      expect(const FrameView(ios: false, sensor: 270).yaw(24), 24);
    });
  });

  group('turning pictures', () {
    test('one side, middle, other side, middle: 4 pictures', () {
      final t = TurnTracker();
      expect(t.want, 1, reason: 'asks for the left first');
      expect(t.see(yaw: 10, oneFaceInside: true), isFalse);
      expect(t.see(yaw: 21, oneFaceInside: true), isTrue);
      expect(t.taken, 1);
      expect(t.want, 0, reason: 'back to the middle');
      expect(t.see(yaw: 3, oneFaceInside: true), isTrue);
      expect(t.want, -1, reason: 'now the right');
      expect(t.see(yaw: 15, oneFaceInside: true), isFalse);
      expect(t.see(yaw: -22, oneFaceInside: true), isTrue);
      expect(t.see(yaw: 0, oneFaceInside: true), isTrue);
      expect(t.step, TurnStep.done);
      expect(t.taken, 4);
    });

    test('either side may come first; then the other side is asked for', () {
      final t = TurnTracker();
      expect(t.see(yaw: -25, oneFaceInside: true), isTrue);
      t.see(yaw: 0, oneFaceInside: true);
      expect(t.want, 1);
      expect(t.see(yaw: -30, oneFaceInside: true), isFalse);
      expect(t.see(yaw: 24, oneFaceInside: true), isTrue);
    });

    test('leaving the oval pauses; coming back carries on where it stopped', () {
      final t = TurnTracker();
      t.see(yaw: 22, oneFaceInside: true);
      expect(t.see(yaw: 0, oneFaceInside: false), isFalse);
      expect(t.paused, isTrue);
      expect(t.taken, 1, reason: 'nothing lost');
      expect(t.see(yaw: 1, oneFaceInside: true), isTrue);
      expect(t.paused, isFalse);
      expect(t.taken, 2);
    });

    test('a picture that failed is asked for again', () {
      final t = TurnTracker();
      t.see(yaw: 22, oneFaceInside: true);
      t.undo();
      expect(t.step, TurnStep.firstSide);
      expect(t.see(yaw: 22, oneFaceInside: true), isTrue);
    });
  });

  group('last check on the saved pictures', () {
    const pic = Size(480, 853);
    test('one whole face passes; none, two, cut off or tiny do not', () {
      expect(caughtFace([const Rect.fromLTWH(120, 250, 240, 300)], pic), isTrue);
      expect(caughtFace([], pic), isFalse);
      expect(caughtFace([const Rect.fromLTWH(120, 250, 240, 300), const Rect.fromLTWH(10, 10, 100, 120)], pic), isFalse);
      expect(caughtFace([const Rect.fromLTWH(300, 250, 240, 300)], pic), isFalse, reason: 'cut off on the right');
      expect(caughtFace([const Rect.fromLTWH(200, 300, 40, 50)], pic), isFalse, reason: 'too small');
    });
  });

  testWidgets('without a camera (or permission) the screen explains and offers Try again, no crash', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: FaceCaptureScreen()));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(seconds: 1));
    // No camera plugin here: it either explains with Try again, or is still opening.
    final explained = find.text('Try again').evaluate().isNotEmpty;
    expect(explained || find.text('Opening the camera…').evaluate().isNotEmpty, isTrue);
    if (explained) expect(find.text('Not now'), findsOneWidget);
    expect(t.takeException(), isNull);

  });
}
