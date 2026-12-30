import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/notifications/notifications.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

void showNotifications(BuildContext context) {
  // Signed in: the real notifications (GET /me/notifications); the demo keeps its own list.
  bool signedIn = false;
  try {
    signedIn = context.read<AccountStore>().user != null;
  } catch (_) {}
  if (signedIn) {
    openNotifications(context, 'customer');
    return;
  }
  showDjSheet(

    context,
    builder: (ctx) {
      final inbox = ctx.watch<JobStore>().inbox;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Notifications', style: dj(20, weight: 800)),
          SizedBox(height: 12),
          if (inbox.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Column(
                children: [
                  Icon(Symbols.notifications_off_rounded, size: 40, color: DJ.faint),
                  SizedBox(height: 10),
                  Text('You’re all caught up', style: dj(15, weight: 700)),
                  Text('Updates about your jobs will show up here.', style: dj(13, color: DJ.mute)),
                ],
              ),
            )
          else
            for (final n in inbox.take(20))
              Container(
                padding: EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: DJ.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconTile(Symbols.notifications_rounded, size: 36, radius: 10),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.title, style: dj(14, weight: 700)),
                          Text(n.body, style: dj(13, color: DJ.mute, height: 1.35)),
                        ],
                      ),
                    ),
                    Text(_ago(n.at), style: dj(12, color: DJ.faint)),
                  ],
                ),
              ),
        ],
      );
    },
  );
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  return '${d.inHours}h';
}
