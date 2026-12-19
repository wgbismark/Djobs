import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/brand.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Slide-down in-app notification (maps to push in production).
class NoticeOverlay extends StatefulWidget {
  NoticeOverlay({super.key, required this.child, required this.onOpen});
  final Widget child;
  final VoidCallback onOpen;
  @override
  State<NoticeOverlay> createState() => _NoticeOverlayState();
}

class _NoticeOverlayState extends State<NoticeOverlay> {
  Notice? _shown;
  bool _visible = false;
  Timer? _hide;
  WorkStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.read<WorkStore>();
    if (s != _store) {
      _store?.notice.removeListener(_onNotice);
      _store = s..notice.addListener(_onNotice);
    }
  }

  void _onNotice() {
    final n = _store!.notice.value;
    // No job alerts until the artisan is signed in and verified.
    if (n == null || !context.read<SessionStore>().verified) return;
    _hide?.cancel();
    setState(() {
      _shown = n;
      _visible = true;
    });
    _hide = Timer(Duration(milliseconds: 3800), _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    setState(() => _visible = false);
    _store?.clearNotice();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _store?.notice.removeListener(_onNotice);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    return Stack(
      children: [
        widget.child,
        AnimatedPositioned(
          duration: Duration(milliseconds: 400),
          curve: DJ.sheetCurve,
          left: 10,
          right: 10,
          top: _visible ? top : -140,
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: Duration(milliseconds: 300),
            child: Material(
              color: Colors.transparent,
              child: Tap(
                onTap: () {
                  _dismiss();
                  widget.onOpen();
                },
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: DJ.ink,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: Color(0x80000000), offset: Offset(0, 16), blurRadius: 30, spreadRadius: -12)],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: DJ.cream, borderRadius: BorderRadius.circular(10)),
                        child: DjMark(size: 24, fg: DJ.brandNavy),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_shown?.title ?? '', style: dj(13.5, weight: 700, color: DJ.cream)),
                            SizedBox(height: 2),
                            Text(
                              _shown?.body ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: dj(12.5, color: DJ.cream.withValues(alpha: .75), height: 1.35),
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
        ),
      ],
    );
  }
}
