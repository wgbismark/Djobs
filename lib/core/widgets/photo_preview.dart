import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Lets go of any text box before a photo is picked or shown.
///
/// Android's back key hides the keyboard but leaves the box focused; when the camera,
/// a sheet or the preview closes, Flutter gives focus back to it, so the keyboard pops
/// up and the form jumps to that box (e.g. the partner manager search). Call this first.
void dropFocus() => FocusManager.instance.primaryFocus?.unfocus();

/// What the person decided after seeing the picture they just took or picked.
enum PhotoChoice { use, again }

/// "Use this photo?": the picture full screen before anything is sent, so a blurry
/// or wrong one can be taken again. Null = closed (nothing is sent).
Future<PhotoChoice?> previewPhoto(
  BuildContext context,
  Uint8List bytes, {
  String title = 'Use this photo?',
  String? hint,
  String use = 'Use this photo',
  String again = 'Take another',
}) {
  dropFocus();
  return Navigator.of(context).push<PhotoChoice>(
  PageRouteBuilder(
    opaque: false,
    transitionDuration: Duration(milliseconds: calm(context) ? 0 : 320),
    reverseTransitionDuration: Duration(milliseconds: calm(context) ? 0 : 220),
    pageBuilder: (_, _, _) => _PhotoPage(bytes: bytes, title: title, hint: hint, use: use, again: again),
    transitionsBuilder: (_, a, _, c) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(CurvedAnimation(parent: a, curve: DJ.sheetCurve)), child: c),
    ),
  ),
  );
}

/// A picture already added, full screen (pinch to zoom). With [onRemove] it also offers
/// "Remove", after asking; returns true when removed.
Future<bool> viewPhoto(BuildContext context, ImageProvider image, {String? title, bool canRemove = true, String removeLabel = 'Remove this photo'}) async {
  dropFocus();
  final removed = await Navigator.of(context).push<bool>(
    PageRouteBuilder(
      opaque: false,
      transitionDuration: Duration(milliseconds: calm(context) ? 0 : 300),
      pageBuilder: (_, _, _) => _PhotoPage(image: image, title: title ?? '', removeLabel: canRemove ? removeLabel : null),
      transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    ),
  );
  return removed == true;
}

/// "Remove this photo?" — nothing is removed by a slip of the finger.
Future<bool> confirmRemovePhoto(BuildContext context, {String what = 'photo'}) async =>
    await showDjSheet<bool>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(Symbols.delete_rounded, size: 56, radius: 18, bg: DJ.redSoft, fg: DJ.red)),
          const SizedBox(height: 12),
          Text('Remove this $what?', textAlign: TextAlign.center, style: djDisplay(22)),
          const SizedBox(height: 6),
          Text('You can add another one after.', textAlign: TextAlign.center, style: dj(14, color: DJ.mute)),
          const SizedBox(height: 18),
          DjButton('Remove', variant: BtnVariant.danger, icon: Symbols.delete_rounded, onPressed: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 8),
          DjButton('Keep it', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx, false)),
        ],
      ),
    ) ==
    true;

class _PhotoPage extends StatelessWidget {
  const _PhotoPage({this.bytes, this.image, required this.title, this.hint, this.use, this.again, this.removeLabel});
  final Uint8List? bytes;
  final ImageProvider? image;
  final String title;
  final String? hint, use, again, removeLabel;

  bool get _choosing => use != null;

  @override
  Widget build(BuildContext context) {
    final img = image ?? MemoryImage(bytes!);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xF5000000),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Symbols.close_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(17, weight: 750, color: Colors.white)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image(
                          image: img,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text('This photo can’t be shown.', textAlign: TextAlign.center, style: dj(15, color: Colors.white70)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                  child: Text(hint!, textAlign: TextAlign.center, style: dj(13.5, color: Colors.white70, height: 1.4)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: _choosing
                    ? Row(
                        children: [
                          Expanded(
                            child: DjButton(
                              again!,
                              variant: BtnVariant.secondaryDark,
                              icon: Symbols.refresh_rounded,
                              onPressed: () => Navigator.pop(context, PhotoChoice.again),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DjButton(
                              use!,
                              variant: BtnVariant.gold,
                              icon: Symbols.check_rounded,
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                Navigator.pop(context, PhotoChoice.use);
                              },
                            ),
                          ),
                        ],
                      )
                    : removeLabel == null
                    ? const SizedBox.shrink()
                    : DjButton(
                        removeLabel!,
                        variant: BtnVariant.danger,
                        icon: Symbols.delete_rounded,
                        onPressed: () async {
                          if (await confirmRemovePhoto(context) && context.mounted) Navigator.pop(context, true);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
