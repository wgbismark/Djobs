import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/request/request_screen.dart';
import 'package:djobs/customer/screens/tracking/tracking_screen.dart';
import 'package:djobs/customer/state/job_store.dart';

/// "What do you need?": pick a service, then go straight to the booking form.
Future<void> startBooking(BuildContext context) async {
  final store = context.read<JobStore>();
  if (store.job?.isLive == true) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('You have a booking in progress. Finish or cancel it first.')));
    return;
  }
  final cat = await showDjSheet<String>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('What do you need?', style: djDisplay(24)),
        const SizedBox(height: 14),
        for (final (i, c) in categories.indexed)
          Reveal(
            index: i,
            from: const Offset(0, 12),
            child: DjCard(
              margin: const EdgeInsets.only(bottom: 9),
              onTap: () => Navigator.pop(ctx, c.id),
              child: Row(
                children: [
                  IconTile(c.icon, size: 44, radius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(c.name, style: dj(15, weight: 750)), Text(c.desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.mute))],
                    ),
                  ),
                  Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                ],
              ),
            ),
          ),
      ],
    ),
  );
  if (cat == null || !context.mounted) return;
  store.startDraft(cat);
  await djPush(context, RequestScreen());
}

/// Edit the open request (it is withdrawn and sent again with the changes).
/// Edit keeps the booking's own trade, not whatever was last drafted.
Future<void> editRequest(BuildContext context) {
  final store = context.read<JobStore>();
  final job = store.job;
  if (job != null) store.draftCategory = job.category;
  return djPush(context, RequestScreen(edit: true));
}

/// Cancel: free while still waiting for estimates; a booked job shows its call-out rules.
Future<void> cancelBookingFlow(BuildContext context) async {
  final store = context.read<JobStore>();
  final job = store.job;
  if (job == null) return;
  if (job.status != JobStatus.open) return showCancelSheet(context);
  final reason = await showDjSheet<String>(context, scroll: true, builder: (_) => const _CancelRequestSheet());
  if (reason == null || !context.mounted) return;
  final err = await store.cancelBooking(reason: reason.isEmpty ? null : reason);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: err == null ? null : DJ.red, content: Text(err ?? 'Request cancelled. Nobody was charged.')),
  );
}

class _CancelRequestSheet extends StatefulWidget {
  const _CancelRequestSheet();
  @override
  State<_CancelRequestSheet> createState() => _CancelRequestSheetState();
}

class _CancelRequestSheetState extends State<_CancelRequestSheet> {
  String _why = '';
  static const _reasons = ['I fixed it myself', 'I found someone else', 'Estimates are too high', 'I booked by mistake'];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Cancel this request?', style: djDisplay(24)),
      const SizedBox(height: 8),
      Text('No artisan is booked yet, so it’s free. Artisans who sent estimates will be told.', style: dj(14, color: DJ.mute, height: 1.5)),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final r in _reasons) DjChip(r, active: _why == r, onTap: () => setState(() => _why = _why == r ? '' : r))]),
      const SizedBox(height: 18),
      DjButton('Cancel request', variant: BtnVariant.danger, onPressed: () => Navigator.pop(context, _why)),
      const SizedBox(height: 6),
      DjButton('Keep it', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(context)),
    ],
  );
}
