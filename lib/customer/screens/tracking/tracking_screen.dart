import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/chat/chat_screen.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/weather/weather_card.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/review/review_screen.dart';
import 'package:djobs/customer/screens/tracking/materials_card.dart';

class TrackingScreen extends StatelessWidget {
  TrackingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final job = store.job;
    if (job == null || job.artisanId == null) return Scaffold();
    final a = artisanById(job.artisanId!);
    if (job.status == JobStatus.cancelled) return _CancelledView(job: job, a: a);

    final idx = stageIndex(job.status);
    final canCancel = const [JobStatus.accepted, JobStatus.onWay, JobStatus.arrived, JobStatus.revision].contains(job.status);
    final eta = switch (job.status) {
      JobStatus.accepted => 'Leaving ${a.avail}',
      JobStatus.onWay => job.ride != null ? '${job.ride!.name} · ${job.ride!.eta} away' : 'About 18 min away',
      JobStatus.arrived || JobStatus.revision => 'At your gate',
      JobStatus.inProgress => 'Working now',
      _ => null,
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Your booking',
              sub: job.id,
              onBack: () => Navigator.pop(context),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconBtn(Symbols.science_rounded, iconSize: 20, color: DJ.teal, onTap: () => showSimPanel(context)),
                  if (canCancel)
                    Tap(
                      onTap: () => showCancelSheet(context),
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Cancel', style: dj(14, weight: 700, color: DJ.red)),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  mapsOn ? _GoogleLive(a: a, eta: eta, job: job) : _LiveMap(a: a, idx: idx, eta: eta, job: job),
                  if (Weather.enabled && context.watch<AuthStore>().address != null) ...[
                    SizedBox(height: 12),
                    WeatherCard(address: context.watch<AuthStore>().address, compact: true),
                  ],
                  SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: Duration(milliseconds: 300),
                    layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur, const SizedBox(width: double.infinity)]),
                    child: Text(statusTitle(job), key: ValueKey(job.status), style: dj(23, weight: 800, spacing: -.015)),
                  ),
                  if (job.status == JobStatus.revision && job.revision != null) _FeeUpdateCard(job: job),
                  if (job.materials != null) MaterialsCard(job: job),
                  SizedBox(height: 14),
                  DjCard(
                    child: Row(
                      children: [
                        PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 46),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(15, weight: 750)),
                              SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  VerifiedPill(),
                                  Text('Fee ₵${job.finalFee}', style: dj(12.5, weight: 650, color: DJ.mute)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconBtn(Symbols.chat_rounded, bg: DJ.tealSoft, color: DJ.teal, iconSize: 21, onTap: () => job.serverId != null
                              ? djPush(context, ChatScreen(jobId: job.serverId!, me: 'customer', other: a.first, jobRef: job.serverRef))
                              : _relay(context, a.first, chat: true),
                        ),
                        SizedBox(width: 8),
                        IconBtn(Symbols.call_rounded, bg: DJ.navy, color: DJ.paper, iconSize: 21, fill: true, onTap: () => _relay(context, a.first)),
                      ],
                    ),
                  ),
                  _MediaRefresh(serverId: job.serverId),
                  if (job.status == JobStatus.completed || job.disputed) _CheckWork(job: job, first: a.first),
                  const SizedBox(height: 10),
                  ReportButton(
                    side: CaseSide.customer,
                    jobId: job.id,
                    serverJobId: job.serverId,
                    canAddPhotos: job.status == JobStatus.completed || job.disputed,
                    photosSent: mediaOf(job.media, MediaStage.after),
                  ),
                  if (job.media.isNotEmpty) ...[
                    SectionLabel('Photos'),
                    StagedJobMedia(
                      media: job.media,
                      stages: job.status == JobStatus.completed || job.disputed ? const [MediaStage.before, MediaStage.after] : MediaStage.values,
                      who: {MediaStage.before: 'from your booking', MediaStage.workDone: 'by ${a.first}', MediaStage.after: 'by you'},
                    ),
                  ],
                  SectionLabel('Progress'),
                  for (var i = 0; i < stages.length; i++) _StageRow(i: i, idx: idx, status: job.status),
                  if (job.status == JobStatus.accepted)
                    Container(
                      margin: EdgeInsets.only(top: 10),
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Symbols.tips_and_updates_rounded, size: 18, color: DJ.teal),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'We’ll notify you when ${a.first} sets off. You can follow them live on the map.',
                              style: dj(13, color: DJ.teal, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (job.status == JobStatus.completed && !job.disputed && !context.watch<CaseStore>().held(CaseSide.customer, job.id))
              FooterBar(
                child: DjButton(
                  'Confirm & rate',
                  variant: BtnVariant.gold,
                  icon: Symbols.task_alt_rounded,
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReviewScreen())),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _relay(BuildContext context, String first, {bool chat = false}) {
    showDjSheet(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(chat ? Symbols.chat_rounded : Symbols.call_rounded, size: 52, radius: 16),
          SizedBox(height: 12),
          Text(chat ? 'Chat with $first' : 'Call $first', style: dj(20, weight: 800)),
          SizedBox(height: 6),
          Text('Calls and chats go through D-JOBS so both your numbers stay private.', style: dj(14.5, color: DJ.mute, height: 1.5)),
          SizedBox(height: 18),
          DjButton(chat ? 'Open chat (coming with backend)' : 'Call via D-JOBS relay', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }
}

/// Gets fresh picture links (they last 30 minutes) each time the booking opens.
class _MediaRefresh extends StatefulWidget {
  const _MediaRefresh({required this.serverId});
  final String? serverId;
  @override
  State<_MediaRefresh> createState() => _MediaRefreshState();
}

class _MediaRefreshState extends State<_MediaRefresh> {
  @override
  void initState() {
    super.initState();
    if (widget.serverId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<JobStore>().refreshMedia();
      });
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// "Check the work": the artisan's photos and video before the customer confirms,
/// and the customer's own photos while they can still add them.
class _CheckWork extends StatelessWidget {
  const _CheckWork({required this.job, required this.first});
  final Job job;
  final String first;

  @override
  Widget build(BuildContext context) {
    final done = mediaOf(job.media, MediaStage.workDone);
    final mine = mediaOf(job.media, MediaStage.after);
    final room = workRoom(mine);
    final canAdd = job.serverId != null && context.read<JobStore>().api != null && (room.photos > 0 || room.videos > 0);
    return Rise(
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: DjCard(
          border: job.disputed ? DJ.gold : DJ.teal.withValues(alpha: .35),
          borderWidth: 1.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(job.disputed ? Symbols.gavel_rounded : Symbols.fact_check_rounded, size: 40, radius: 12, bg: job.disputed ? DJ.goldSoft : DJ.tealSoft, fg: job.disputed ? DJ.goldInk : DJ.teal),
                  const SizedBox(width: 12),
                  Expanded(child: Text(job.disputed ? 'Your complaint is open' : 'Check the work', style: dj(16.5, weight: 800))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                job.disputed
                    ? 'D-JOBS is looking into it, and the money stays held. Photos of the finished work help us decide.'
                    : done.isEmpty
                    ? '$first didn’t add photos of the work. Have a look yourself before you confirm.'
                    : 'Look at $first’s photos of the work before you confirm.',
                style: dj(13.5, color: DJ.mute, height: 1.45),
              ),
              if (done.any((m) => m['url'] != null)) ...[
                const SizedBox(height: 12),
                StagedJobMedia(media: done, stages: const [MediaStage.workDone], who: {MediaStage.workDone: 'by $first'}, height: 84),
              ],
              if (mine.any((m) => m['url'] != null)) ...[
                const SizedBox(height: 12),
                StagedJobMedia(media: mine, stages: const [MediaStage.after], who: const {MediaStage.after: 'by you'}),
              ],
              if (canAdd) ...[
                const SizedBox(height: 12),
                DjButton(
                  mine.isEmpty ? 'Add your photos' : 'Add more photos',
                  variant: BtnVariant.secondary,
                  height: 48,
                  icon: Symbols.add_a_photo_rounded,
                  onPressed: () => addAfterPhotos(context, job, first),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The customer adds photos of the finished work (POST /jobs/{job}/after-media).
Future<bool> addAfterPhotos(BuildContext context, Job job, String first) async {
  final store = context.read<JobStore>();
  final api = store.api;
  if (api == null || job.serverId == null) return false;
  final ok = await djPush<bool>(
    context,
    WorkMediaScreen(
      draftKey: 'after:${job.serverId}',
      title: 'Add photos of the finished work',
      lead: job.disputed
          ? 'Show D-JOBS what’s wrong. The photos go with your complaint.'
          : 'Show how the work looks now. You can also add photos when you confirm.',
      sent: mediaOf(job.media, MediaStage.after),
      sentTitle: 'Your photos already with the job',
      action: (n) => n == 0 ? 'Send photos' : 'Send $n picture${n == 1 ? '' : 's'}',
      privacy: 'Only you, $first and D-JOBS staff can see these.',
      send: apiSender(api),
      submit: store.addAfterMedia,
    ),
  );
  if (ok == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Your photos are with the job.')));
  }
  return ok == true;
}

class _LiveMap extends StatelessWidget {

  const _LiveMap({required this.a, required this.idx, required this.eta, required this.job});
  final Artisan a;
  final int idx;
  final String? eta;
  final Job job;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final pos = idx <= 1
            ? Offset(24, 104)
            : idx == 2
            ? Offset(w * .48, 48)
            : Offset(w - 68, 32);
        return MapBox(
          height: 170,
          children: [
            Positioned.fill(child: CustomPaint(painter: _RoutePainter())),
            Positioned(right: 34, top: 16, child: Icon(Symbols.home_pin_rounded, size: 36, fill: 1, color: DJ.navy)),
            AnimatedPositioned(
              duration: Duration(milliseconds: 1200),
              curve: Curves.easeInOutCubic,
              left: pos.dx,
              top: pos.dy,
              child: PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 36, ring: true),
            ),
            if (eta != null)
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(10), boxShadow: DJ.floating),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (job.ride != null && job.status == JobStatus.onWay) ...[
                        Icon(Symbols.local_taxi_rounded, size: 16, fill: 1, color: job.ride!.tone),
                        SizedBox(width: 6),
                      ],
                      Text(eta!, style: dj(12.5, weight: 700)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(s.width * .11, s.height * .83)
      ..cubicTo(s.width * .31, s.height * .77, s.width * .34, s.height * .4, s.width * .54, s.height * .44)
      ..cubicTo(s.width * .74, s.height * .48, s.width * .8, s.height * .23, s.width * .86, s.height * .25);
    final paint = Paint()
      ..color = DJ.navy.withValues(alpha: .5)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final m in p.computeMetrics()) {
      for (double d = 0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StageRow extends StatelessWidget {
  const _StageRow({required this.i, required this.idx, required this.status});
  final int i, idx;
  final JobStatus status;
  @override
  Widget build(BuildContext context) {
    final done = i < idx || (i == idx && status == JobStatus.completed);
    final now = i == idx && !done;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: Duration(milliseconds: 300),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done
                        ? DJ.navy
                        : now
                        ? DJ.gold
                        : DJ.white,
                    border: done || now ? null : Border.all(color: DJ.line, width: 2),
                  ),
                  child: done
                      ? Icon(Symbols.check_rounded, size: 15, color: DJ.paper, weight: 700)
                      : now
                      ? Center(child: PulseDot(color: DJ.ink, size: 6))
                      : null,
                ),
                if (i < stages.length - 1)
                  Expanded(
                    child: Container(width: 2, margin: EdgeInsets.symmetric(vertical: 2), color: done ? DJ.navy : DJ.line),
                  ),
              ],
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 1, bottom: 18),
              child: Text(
                stages[i].title,
                style: dj(14.5, weight: now ? 750 : 550, color: done || now ? DJ.navy : DJ.faint),
              ),
            ),
          ),

        ],
      ),
    );
  }
}

class _FeeUpdateCard extends StatefulWidget {
  const _FeeUpdateCard({required this.job});
  final Job job;
  @override
  State<_FeeUpdateCard> createState() => _FeeUpdateCardState();
}

class _FeeUpdateCardState extends State<_FeeUpdateCard> {
  bool _topup = false;
  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final rv = job.revision!;
    final diff = rv.fee - job.finalFee;
    final co = calloutFor(job);
    return Rise(
      child: DjCard(
        margin: EdgeInsets.only(top: 14),
        border: DJ.gold,
        borderWidth: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Symbols.edit_note_rounded, size: 18, color: DJ.goldDeep),
                SizedBox(width: 8),
                Text('UPDATED FEE AFTER INSPECTION', style: dj(12, weight: 800, color: DJ.goldDeep, spacing: .08)),
              ],
            ),
            SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '₵${job.finalFee}',
                  style: dj(16, color: DJ.faint, decoration: TextDecoration.lineThrough),
                ),
                SizedBox(width: 12),
                Text('₵${rv.fee}', style: dj(30, weight: 850)),
                SizedBox(width: 12),
                Text('${diff > 0 ? '+' : ''}₵$diff', style: dj(13, weight: 700, color: diff > 0 ? DJ.red : DJ.teal)),
              ],
            ),
            SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: DJ.paper, borderRadius: BorderRadius.circular(10)),
              child: Text('“${rv.reason}”', style: dj(14, height: 1.45)),
            ),
            SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: DjButton('Decline', variant: BtnVariant.secondary, onPressed: () => showCancelSheet(context)),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: DjButton(
                    diff > 0 ? 'Approve & pay ₵$diff' : 'Approve new fee',
                    variant: BtnVariant.gold,
                    onPressed: () => diff > 0 ? setState(() => _topup = true) : context.read<JobStore>().approveRevision(),
                  ),
                ),
              ],
            ),
            if (_topup)
              Rise(
                child: Container(
                  margin: EdgeInsets.only(top: 12),
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      Spinner(size: 16, color: DJ.goldDeep),
                      SizedBox(width: 10),
                      Expanded(child: Text('MoMo prompt sent for ₵$diff', style: dj(13.5))),
                      DjButton('Approved', height: 36, expand: false, onPressed: () => context.read<JobStore>().approveRevision()),
                    ],
                  ),
                ),
              ),
            SizedBox(height: 10),
            Text('Declining cancels the job with a call-out fee of ${ghs(co.total)}.', style: dj(12, color: DJ.mute)),
          ],
        ),
      ),
    );
  }
}

void showCancelSheet(BuildContext context) {
  final store = context.read<JobStore>();
  final job = store.job!;
  final a = artisanById(job.artisanId!);
  final co = calloutFor(job);
  showDjSheet(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cancel this job?', style: dj(20, weight: 800)),
        SizedBox(height: 8),
        if (co.total == 0)
          Text('${a.first} hasn’t set off yet, so you’ll get a full refund of ${ghs(job.paid)}.', style: dj(14.5, color: DJ.mute, height: 1.5))
        else ...[
          Text(
            '${a.first} has ${job.status == JobStatus.onWay ? 'already set off' : 'already come to your home'}. A call-out fee compensates them for transport${job.status == JobStatus.onWay ? '' : ' and their time'}.',
            style: dj(14.5, color: DJ.mute, height: 1.5),
          ),
          SizedBox(height: 14),
          DjCard(
            child: Column(
              children: [
                MoneyRow('Transport${job.ride != null ? ' · ${job.ride!.name}' : ''}', ghs(co.transport)),
                if (co.inconvenience > 0) MoneyRow('Inconvenience', ghs(co.inconvenience)),
                MoneyRow('Call-out fee to artisan', ghs(co.total), strong: true),
                DashedDivider(),
                MoneyRow('Refunded to your MoMo', ghs(job.paid - co.total), strong: true),
              ],
            ),
          ),
        ],
        SizedBox(height: 16),
        DjButton(
          'Cancel${co.total > 0 ? ' and pay ${ghs(co.total)} call-out' : ''}',
          variant: BtnVariant.danger,
          onPressed: () async {
            Navigator.pop(ctx);
            final err = await store.cancelBooking(reason: 'Cancelled by the customer');
            if (err != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(err)));
            }
          },
        ),
        SizedBox(height: 10),
        DjButton('Keep the job', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx)),
      ],
    ),
  );
}

/// SIM: lets you play the artisan's side until the artisan app exists.
void showSimPanel(BuildContext context) {
  showDjSheet(
    context,
    builder: (ctx) {
      final s = ctx.watch<JobStore>();
      final next = s.nextSimLabel;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(Symbols.science_rounded, size: 40),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Demo: artisan side', style: dj(18, weight: 800)),
                    Text('Removed when the artisan app + backend are live.', style: dj(12.5, color: DJ.mute)),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          _SimSwitch('Auto-play artisan steps', s.autoPlay, (v) => s.setAutoPlay(v)),
          _SimSwitch('Materials: shop price went up (>10%)', s.simPriceUp, (v) => s.setSim(priceUp: v)),
          _SimSwitch('Materials: wrong shop code', s.simWrongCode, (v) => s.setSim(wrongCode: v)),
          SizedBox(height: 14),
          DjButton(next ?? 'Waiting on you (customer)', icon: Symbols.skip_next_rounded, onPressed: next == null ? null : s.simNext),
        ],
      );
    },
  );
}

class _SimSwitch extends StatelessWidget {
  const _SimSwitch(this.label, this.value, this.onChanged);
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label, style: dj(14, weight: 600))),
        Switch.adaptive(value: value, onChanged: onChanged, activeTrackColor: DJ.teal),
      ],
    ),
  );
}

class _CancelledView extends StatelessWidget {
  const _CancelledView({required this.job, required this.a});
  final Job job;
  final Artisan a;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(24, 40, 24, 20),
                children: [
                  Center(
                    child: Illo(Img.illoCancelled, height: 130, icon: Symbols.event_busy_rounded, tint: DJ.sand, iconColor: DJ.mute),
                  ),
                  SizedBox(height: 18),
                  Text('Job cancelled', textAlign: TextAlign.center, style: djDisplay(28, weight: 800, width: 104)),
                  SizedBox(height: 8),
                  Text(
                    (job.callout?.total ?? 0) > 0
                        ? '${a.first} received a call-out fee for coming out. Your refund is on its way.'
                        : 'You’ve been refunded in full.',
                    textAlign: TextAlign.center,
                    style: dj(15.5, color: DJ.mute, height: 1.5),
                  ),
                  SizedBox(height: 24),
                  DjCard(
                    child: Column(
                      children: [
                        MoneyRow('Held in escrow', ghs(job.paid)),
                        MoneyRow('Call-out fee to ${a.first}', '– ${ghs(job.callout?.total ?? 0)}', muted: true),
                        DashedDivider(),
                        MoneyRow('Refunded to ${job.network}', ghs(job.refund ?? job.paid), strong: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FooterBar(
              child: DjButton(
                'Back to home',
                onPressed: () {
                  context.read<JobStore>().archive();
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Real Google map: the artisan's photo glides along the road route to your pin.
class _GoogleLive extends StatefulWidget {
  const _GoogleLive({required this.a, required this.eta, required this.job});
  final Artisan a;
  final String? eta;
  final Job job;
  @override
  State<_GoogleLive> createState() => _GoogleLiveState();
}

class _GoogleLiveState extends State<_GoogleLive> {
  RouteInfo? _route;

  /// Where the job is: the pin it was booked with, else the saved address.
  LatLng get _home {
    final j = widget.job;
    if (j.lat != null) return LatLng(j.lat!, j.lng!);
    final ad = context.read<AuthStore>().address;
    if (ad?.lat != null) return LatLng(ad!.lat!, ad.lng!);
    return pinFor(ad?.area ?? 'East Legon');
  }

  /// The artisan's real position from the server once they share it.
  LatLng? get _live => widget.job.artisanLat == null ? null : LatLng(widget.job.artisanLat!, widget.job.artisanLng!);

  late final LatLng _demoFrom = () {
    final p = pinFor(widget.a.area);
    return Geo.meters(p, _home) < 1500 ? LatLng(_home.latitude + .021, _home.longitude - .026) : p;
  }();

  LatLng get _from => _live ?? _demoFrom;

  double get _progress => _live != null && widget.job.status != JobStatus.arrived ? 0 : switch (widget.job.status) {
    JobStatus.accepted => 0,
    JobStatus.onWay => .55,
    _ => 1,
  };

  String? get _eta {
    final r = _route;
    if (r == null || widget.job.status != JobStatus.onWay || widget.job.ride != null) return widget.eta;
    final left = (r.minutes * (1 - _progress)).round().clamp(1, 999);
    final km = (r.meters * (1 - _progress) / 1000).toStringAsFixed(1);
    return 'About $left min · $km km away';
  }

  @override
  Widget build(BuildContext context) {
    final eta = _eta;
    final from = _from;
    return RouteMap(
      // Real positions: redraw when the artisan has moved.
      key: ValueKey('${from.latitude.toStringAsFixed(3)},${from.longitude.toStringAsFixed(3)}'),
      from: from,
      to: _home,
      progress: _progress,
      personId: widget.a.id,
      initials: widget.a.initials,
      tone: widget.a.tone,
      height: 236,
      onRoute: (r) => setState(() => _route = r),
      overlay: [
        if (eta != null)
          Positioned(
            left: 12,
            top: 12,
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: 300),
              transitionBuilder: (c, an) => FadeTransition(
                opacity: an,
                child: SlideTransition(position: Tween(begin: Offset(0, -.4), end: Offset.zero).animate(an), child: c),
              ),
              child: Container(
                key: ValueKey(eta),
                padding: EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(12), boxShadow: DJ.floating),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.job.status == JobStatus.onWay) ...[
                      PulseDot(),
                      SizedBox(width: 7),
                    ],
                    if (widget.job.ride != null && widget.job.status == JobStatus.onWay) ...[
                      Icon(Symbols.local_taxi_rounded, size: 16, fill: 1, color: widget.job.ride!.tone),
                      SizedBox(width: 6),
                    ],
                    Text(eta, style: dj(12.5, weight: 700)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
