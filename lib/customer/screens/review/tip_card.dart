import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Tip after confirming (API: POST /jobs/{job}/tip). SIM: no MoMo prompt yet.
class TipCard extends StatefulWidget {
  const TipCard({super.key, required this.first});
  final String first;
  @override
  State<TipCard> createState() => _TipCardState();
}

class _TipCardState extends State<TipCard> {
  int? _amount;
  bool _busy = false, _sent = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) => DjCard(
    padding: const EdgeInsets.all(20),
    child: AnimatedSize(
      duration: const Duration(milliseconds: 360),
      curve: DJ.sheetCurve,
      child: _sent
          ? Column(
              children: [
                const SuccessMark(size: 120),
                Text('₵$_amount tip sent to ${widget.first}', textAlign: TextAlign.center, style: dj(17, weight: 800)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Add a tip for ${widget.first}?', style: dj(17, weight: 800)),
                const SizedBox(height: 4),
                Text('All of it goes to them. D-JOBS takes nothing.', style: dj(14, color: DJ.mute)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in const [5, 10, 20, 50])
                      DjChip('₵$a', active: _amount == a, onTap: _busy ? null : () => setState(() => _amount = _amount == a ? null : a)),
                  ],
                ),
                if (_amount != null) ...[
                  const SizedBox(height: 16),
                  DjButton('Send ₵$_amount tip', variant: BtnVariant.gold, loading: _busy, onPressed: _send),
                ],
              ],
            ),
    ),
  );
}
