import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/chat/chat_screen.dart';
import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/customer/screens/bookings/booking_actions.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/shell/job_router.dart';

/// The customer's bookings, in three tabs:
/// Open (requests collecting estimates, each with the estimates received so far),
/// In progress (booked jobs to track) and Past (done and cancelled).
class BookingsScreen extends StatefulWidget {
  BookingsScreen({super.key});
  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

enum _Tab { open, active, past }

bool _isPast(Json r) => const ['cancelled', 'rated'].contains(r['status']);

class _BookingsScreenState extends State<BookingsScreen> {
  List<Json>? _rows;
  final _estimates = <String, List<Json>>{};
  _Tab? _tab;
  String? _busy; // the request being opened

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (context.read<AccountStore>().user == null) {
      if (mounted) setState(() => _rows = const []);
      return;
    }
    final api = context.read<DjobsApi>();
    try {
      final rows = ((await api.listMyJobs())['data'] as List? ?? const []).whereType<Json>().toList();
      // The estimates of every open request, side by side.
      await Future.wait([
        for (final r in rows.where((r) => r['status'] == 'open'))
          api.listEstimates('${r['id']}').then<void>(
            (e) {
              _estimates['${r['id']}'] = (e['data'] as List? ?? const []).whereType<Json>().toList();
            },
            onError: (Object _) {},
          ),
      ]);
      if (mounted) setState(() => _rows = rows);
    } on ApiException {
      if (mounted) setState(() => _rows ??= const []);
    }
  }

  /// Follows the request (estimates, payment, tracking) and opens it.
  Future<void> _open(Json r) async {
    setState(() => _busy = '${r['id']}');
    await context.read<JobStore>().follow(r);
    if (!mounted) return;
    setState(() => _busy = null);
    openCurrentJob(context);
  }

  Future<void> _edit(Json r) async {
    await context.read<JobStore>().follow(r);
    if (!mounted) return;
    await editRequest(context);
    if (mounted) _refresh();
  }

  Future<void> _cancel(Json r) async {
    final store = context.read<JobStore>();
    if (store.job?.serverId == r['id']) {
      await cancelBookingFlow(context);
    } else {
      final go = await showDjSheet<bool>(
        context,
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cancel ${r['ref']}?', style: djDisplay(24)),
            SizedBox(height: 8),
            Text('Artisans who sent estimates are told. Nothing has been paid, so nobody is charged.', style: dj(14, color: DJ.mute, height: 1.45)),
            SizedBox(height: 18),
            DjButton('Cancel this request', variant: BtnVariant.danger, onPressed: () => Navigator.pop(ctx, true)),
            SizedBox(height: 6),
            DjButton('Keep it', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      );
      if (go != true || !mounted) return;
      try {
        await context.read<DjobsApi>().cancelJob('${r['id']}', reason: 'Cancelled by the customer');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text('${r['ref']} cancelled. Nobody was charged.')));
      } on ApiException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e.message)));
      }
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final live = store.job;
    final rows = _rows;
    final open = (rows ?? const <Json>[]).where((r) => r['status'] == 'open').toList();
    final active = (rows ?? const <Json>[]).where((r) => r['status'] != 'open' && !_isPast(r)).toList();
    final past = (rows ?? const <Json>[]).where(_isPast).toList();
    final local = store.history.where((j) => j.serverId == null).toList();
    // A request still being sent (uploads) is not on the server yet.
    final sending = live != null && live.serverId == null && live.isLive ? live : null;
    final counts = {_Tab.open: open.length + (sending == null ? 0 : 1), _Tab.active: active.length, _Tab.past: past.length + local.length};
    final tab = _tab ?? (counts[_Tab.open]! > 0 ? _Tab.open : (counts[_Tab.active]! > 0 ? _Tab.active : _Tab.open));

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          TopBar(title: 'Bookings'),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _Tabs(
              tab: tab,
              counts: counts,
              onTab: (t) => setState(() => _tab = t),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: DJ.teal,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 4, 20, 120),
                children: [
                  if (tab == _Tab.open) Reveal(child: _BookCard(onTap: () => startBooking(context))),
                  if (rows == null)
                    Padding(padding: EdgeInsets.only(top: 40), child: Center(child: Spinner()))
                  else
                    ...switch (tab) {
                      _Tab.open => [
                        if (sending != null) ...[SizedBox(height: 14), _BookingTile(job: sending, onTap: () => openCurrentJob(context))],
                        for (final (i, r) in open.indexed)
                          Reveal(
                            index: i + 1,
                            child: Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: _OpenCard(
                                r: r,
                                estimates: _estimates['${r['id']}'] ?? const [],
                                busy: _busy == '${r['id']}',
                                onOpen: () => _open(r),
                                onEdit: () => _edit(r),
                                onCancel: () => _cancel(r),
                              ),
                            ),
                          ),
                        if (open.isEmpty && sending == null) _Empty('No open requests', 'Book a job above. Estimates from verified artisans show up here.'),
                      ],
                      _Tab.active => [
                        for (final (i, r) in active.indexed)
                          Reveal(index: i, child: Padding(padding: EdgeInsets.only(bottom: 12), child: _ActiveCard(r: r, busy: _busy == '${r['id']}', onOpen: () => _open(r)))),
                        if (active.isEmpty) _Empty('Nothing in progress', 'When you book an artisan, you can track them here.'),
                      ],
                      _Tab.past => [
                        for (final (i, r) in past.indexed) Reveal(index: i, child: Padding(padding: EdgeInsets.only(bottom: 10), child: _ServerTile(r: r))),
                        for (final j in local) Padding(padding: EdgeInsets.only(bottom: 10), child: _BookingTile(job: j)),
                        if (past.isEmpty && local.isEmpty) _Empty('No past bookings', 'Finished and cancelled bookings show here.'),
                      ],
                    },
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Open · In progress · Past, with counts.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.counts, required this.onTab});
  final _Tab tab;
  final Map<_Tab, int> counts;
  final ValueChanged<_Tab> onTab;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(4),
    decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(16)),
    child: Row(
      children: [
        for (final (t, label) in [(_Tab.open, 'Open'), (_Tab.active, 'In progress'), (_Tab.past, 'Past')])
          Expanded(
            child: Tap(
              onTap: () => onTab(t),
              child: AnimatedContainer(
                duration: Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: tab == t ? DJ.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: tab == t ? DJ.liftSm() : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13.5, weight: tab == t ? 800 : 650, color: tab == t ? DJ.navy : DJ.mute))),
                    if ((counts[t] ?? 0) > 0) ...[
                      SizedBox(width: 6),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: tab == t ? DJ.teal : DJ.faint.withValues(alpha: .25), borderRadius: BorderRadius.circular(10)),
                        child: Text('${counts[t]}', style: dj(11.5, weight: 800, color: tab == t ? Colors.white : DJ.mute)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

String _ago(Json r) {
  final t = DateTime.tryParse('${r['created_at']}');
  if (t == null) return '';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
}

/// An open request with the estimates received so far, cheapest first.
class _OpenCard extends StatelessWidget {
  const _OpenCard({required this.r, required this.estimates, required this.busy, required this.onOpen, required this.onEdit, required this.onCancel});
  final Json r;
  final List<Json> estimates;
  final bool busy;
  final VoidCallback onOpen, onEdit, onCancel;

  @override
  Widget build(BuildContext context) {
    final cat = categoryById('${r['category'] ?? 'handyman'}');
    final n = estimates.isNotEmpty ? estimates.length : ((r['estimates_count'] as num?)?.toInt() ?? 0);
    final sorted = [...estimates]..sort((a, b) => ((a['amount'] as num?) ?? 0).compareTo((b['amount'] as num?) ?? 0));
    final urgency = switch (r['urgency']) {
      'now' => 'Needed ASAP',
      'today' => 'Needed today',
      _ => 'Needed this week',
    };
    return DjCard(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(cat.icon, size: 46, radius: 16),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cat.name, style: dj(16, weight: 800)),
                    SizedBox(height: 2),
                    Text('${r['description'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: dj(13.5, color: DJ.mute, height: 1.35)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Symbols.more_vert_rounded, color: DJ.mute),
                onSelected: (v) => v == 'edit' ? onEdit() : onCancel(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Row(children: [Icon(Symbols.edit_rounded, size: 20), SizedBox(width: 10), Text('Edit request')])),
                  PopupMenuItem(value: 'cancel', child: Row(children: [Icon(Symbols.close_rounded, size: 20, color: DJ.red), SizedBox(width: 10), Text('Cancel request', style: TextStyle(color: DJ.red))])),
                ],
              ),
            ],
          ),
          SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(urgency, tone: PillTone.neutral),
              Text('${r['ref'] ?? ''} · ${_ago(r)}', style: djMono(11.5, color: DJ.faint)),
            ],
          ),
          SizedBox(height: 12),
          if (n == 0)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: DJ.sand, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  PulseDot(color: DJ.teal, size: 8),
                  SizedBox(width: 10),
                  Expanded(child: Text('Waiting for estimates from artisans nearby', style: dj(13, color: DJ.mute))),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Text('$n estimate${n == 1 ? '' : 's'}', style: dj(14, weight: 800)),
                if (sorted.isNotEmpty) ...[
                  Text('  ·  from ', style: dj(13, color: DJ.mute)),
                  Text(cedi(((sorted.first['amount'] as num?) ?? 0) / 100), style: dj(14, weight: 800, color: DJ.teal, tabular: true)),
                ],
              ],
            ),
            SizedBox(height: 8),
            for (final e in sorted.take(3)) _EstimateRow(e: e),
            if (sorted.length > 3) Padding(padding: EdgeInsets.only(top: 4), child: Text('+${sorted.length - 3} more', style: dj(12.5, weight: 650, color: DJ.mute))),
          ],
          SizedBox(height: 12),
          DjButton(
            n > 0 ? 'Compare & book' : 'View request',
            icon: n > 0 ? Symbols.compare_arrows_rounded : Symbols.visibility_rounded,
            height: 44,
            loading: busy,
            variant: n > 0 ? BtnVariant.primary : BtnVariant.secondary,
            onPressed: busy ? null : onOpen,
          ),
        ],
      ),
    );
  }
}

/// One estimate: who, how they're rated, how far, how much.
class _EstimateRow extends StatelessWidget {
  const _EstimateRow({required this.e});
  final Json e;
  @override
  Widget build(BuildContext context) {
    final a = (e['artisan'] as Json?) ?? const {};
    final name = '${a['name'] ?? 'Artisan'}';
    final rating = (a['rating'] as num?)?.toDouble();
    final dist = (e['distance_m'] as num?)?.toInt();
    final key = 'live:${a['id'] ?? e['id']}';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          PersonAvatar(id: key, initials: name.isEmpty ? '?' : name.split(' ').map((s) => s.isEmpty ? '' : s[0]).take(2).join(), tone: DJ.brandTeal, size: 38),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14, weight: 700))),
                    SizedBox(width: 4),
                    Icon(Symbols.verified_rounded, size: 15, fill: 1, color: DJ.gold),
                    if (e['pro'] == true) ...[
                      SizedBox(width: 5),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(5)),
                        child: Text('PRO', style: dj(9.5, weight: 800, color: Color(0xFF1A1A1A))),
                      ),
                    ],
                  ],
                ),
                Text(
                  [
                    rating == null ? 'New on D-JOBS' : '★ ${rating.toStringAsFixed(1)}',
                    if (dist != null) dist < 1000 ? '$dist m away' : '${(dist / 1000).toStringAsFixed(1)} km away',
                  ].join(' · '),
                  style: dj(12, color: DJ.mute),
                ),
              ],
            ),
          ),
          Text(cedi(((e['amount'] as num?) ?? 0) / 100), style: dj(16, weight: 800, tabular: true)),
        ],
      ),
    );
  }
}

/// A booked job: where it's at, and a way to track it.
class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.r, required this.busy, required this.onOpen});
  final Json r;
  final bool busy;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final cat = categoryById('${r['category'] ?? 'handyman'}');
    final (label, icon) = switch (r['status']) {
      'accepted' => ('Booked · artisan getting ready', Symbols.event_available_rounded),
      'on_way' => ('Artisan on the way', Symbols.directions_car_rounded),
      'arrived' => ('Artisan has arrived', Symbols.pin_drop_rounded),
      'revision' => ('New fee to approve', Symbols.request_quote_rounded),
      'in_progress' => ('Work in progress', Symbols.construction_rounded),
      'completed' => ('Done · please confirm', Symbols.task_alt_rounded),
      'disputed' => ('Under review by D-JOBS', Symbols.gavel_rounded),
      _ => ('In progress', Symbols.schedule_rounded),
    };
    final fee = r['fee'] as num?;
    return DjCard(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(cat.icon, size: 46, radius: 16),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cat.name, style: dj(16, weight: 800)),
                    Text('${r['description'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(13, color: DJ.mute)),
                  ],
                ),
              ),
              if (fee != null) Text(cedi(fee / 100), style: dj(16, weight: 800, tabular: true)),
            ],
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(icon, size: 20, fill: 1, color: DJ.teal),
                SizedBox(width: 10),
                Expanded(child: Text(label, style: dj(13.5, weight: 700, color: DJ.teal))),
                Text('${r['ref'] ?? ''}', style: djMono(11.5, color: DJ.teal)),
              ],
            ),
          ),
          SizedBox(height: 12),
          DjButton('Track & chat', icon: Symbols.near_me_rounded, height: 46, loading: busy, onPressed: busy ? null : onOpen),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.title, this.sub);
  final String title, sub;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 30),
    child: Column(
      children: [
        Illo(Img.illoEmptyBookings, height: 140, icon: Symbols.event_note_rounded, tint: DJ.sand, iconColor: DJ.faint),
        SizedBox(height: 14),
        Text(title, style: dj(17, weight: 750)),
        SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: dj(14, color: DJ.mute, height: 1.4)),
      ],
    ),
  );
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0E3242), Color(0xFF0A2430)]),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: DJ.gold, borderRadius: BorderRadius.circular(14)),
            child: Icon(Symbols.add_rounded, color: Color(0xFF111113), size: 28, weight: 700),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Book a job', style: dj(17, weight: 850, color: DJ.cream)),
                SizedBox(height: 2),
                Text('Show the problem, get prices from verified artisans.', style: dj(12.5, color: DJ.cream.withValues(alpha: .78), height: 1.35)),
              ],
            ),
          ),
          Icon(Symbols.arrow_forward_rounded, color: DJ.gold),
        ],
      ),
    ),
  );
}

/// A finished or cancelled booking as the server lists it.
class _ServerTile extends StatelessWidget {
  const _ServerTile({required this.r});
  final Json r;
  @override
  Widget build(BuildContext context) {
    final status = '${r['status']}';
    final cat = categoryById('${r['category'] ?? 'handyman'}');
    final at = DateTime.tryParse('${r['created_at']}')?.toLocal();
    final fee = (r['fee'] as num?);
    final chats = ((r['chat'] as Map?)?['messages'] as num?)?.toInt() ?? 0;
    return DjCard(
      child: Row(
        children: [
          IconTile(cat.icon, size: 44, radius: 22),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['description'] ?? cat.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(14.5, weight: 750)),
                SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(status == 'cancelled' ? 'Cancelled' : 'Done', tone: status == 'cancelled' ? PillTone.red : PillTone.neutral),
                    Text('${r['ref'] ?? ''}${at == null ? '' : ' · ${at.day}/${at.month}'}', style: djMono(11.5, color: DJ.faint)),
                  ],
                ),
              ],
            ),
          ),
          if (fee != null && status != 'cancelled') Text(cedi(fee / 100), style: dj(14.5, weight: 750, tabular: true)),
          if (chats > 0) ...[
            const SizedBox(width: 8),
            SoftIconButton(
              Symbols.chat_rounded,
              size: 38,
              color: DJ.accent,
              onTap: () => djPush(
                context,
                ChatScreen(jobId: '${r['id']}', me: 'customer', other: '${(r['artisan'] as Map?)?['name'] ?? 'Your artisan'}'.split(' ').first, jobRef: '${r['ref'] ?? ''}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({required this.job, this.onTap});
  final Job job;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final a = job.artisanId == null ? null : artisanById(job.artisanId!);
    final total = job.finalFee + job.fee + (job.materials?.status == MatStatus.paid ? matDue(job.materials!) : 0);
    final tone = switch (job.status) {
      JobStatus.cancelled => PillTone.red,
      JobStatus.rated => PillTone.neutral,
      _ => PillTone.teal,
    };
    return DjCard(
      onTap: onTap,
      child: Row(
        children: [
          if (a != null)
            PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 44)
          else
            IconTile(categoryById(job.category).icon, size: 44, radius: 22),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${categoryById(job.category).name}${a != null ? ' · ${a.name}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: dj(15, weight: 750),
                ),
                SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(job.sending ? 'Sending…' : statusTitle(job), tone: tone),
                    Text(job.serverRef ?? job.id, style: djMono(11.5, color: DJ.faint)),
                  ],
                ),
              ],
            ),
          ),
          if (a != null && job.status != JobStatus.cancelled) Text(cedi(total), style: dj(14.5, weight: 750, tabular: true)),
          if (onTap != null) Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    );
  }
}
