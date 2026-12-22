import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/assets.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/payments/pay_sheet.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/customer/screens/bookings/booking_actions.dart';
import 'package:djobs/customer/screens/request/request_screen.dart';
import 'package:djobs/customer/screens/tracking/tracking_screen.dart';
import 'package:djobs/customer/screens/estimates/artisan_profile_screen.dart';
import 'package:djobs/customer/screens/estimates/live_artisan_profile_screen.dart';

class EstimatesScreen extends StatefulWidget {
  EstimatesScreen({super.key});
  @override
  State<EstimatesScreen> createState() => _EstimatesScreenState();
}

class _EstimatesScreenState extends State<EstimatesScreen> {
  String _sort = 'Recommended';
  bool _proOnly = false, _fourUp = false;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final job = store.job;
    if (job == null) return Scaffold();
    if (job.status != JobStatus.open) return TrackingScreen();

    final all = job.bids.length;
    final bids = [
      for (final b in job.bids)
        if ((!_proOnly || livePro.contains(b.artisanId)) &&
            (!_fourUp || artisanById(b.artisanId).rating >= 4))
          b,
    ];
    if (_sort == 'Price') bids.sort((a, b) => a.estimate.compareTo(b.estimate));
    if (_sort == 'Rating')
      bids.sort(
        (a, b) =>
            artisanById(b.artisanId).rating
                .compareTo(artisanById(a.artisanId).rating),
      );
    if (_sort == 'Nearest')
      bids.sort(
        (a, b) => (liveDistance[a.artisanId] ?? 1 << 30).compareTo(
          liveDistance[b.artisanId] ?? 1 << 30,
        ),
      );
    final media = [
      if (job.videoSec > 0) 'video',
      if (job.voiceSec > 0) 'voice note',
      if (job.photos > 0) 'photos',
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Compare estimates',
              sub:
                  '${job.serverRef ?? job.id} · sent to verified artisans nearby',
              onBack: () => Navigator.pop(context),
              trailing: PopupMenuButton<String>(
                tooltip: 'Manage request',
                icon: Icon(Symbols.more_vert_rounded, color: DJ.navy),
                onSelected: (v) => v == 'edit'
                    ? editRequest(context)
                    : cancelBookingFlow(context),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Symbols.edit_rounded, size: 20, color: DJ.navy),
                        const SizedBox(width: 10),
                        const Text('Edit request'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'cancel',
                    child: Row(
                      children: [
                        Icon(Symbols.close_rounded, size: 20, color: DJ.red),
                        const SizedBox(width: 10),
                        Text('Cancel request', style: TextStyle(color: DJ.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  _LiveBanner(job: job),
                  if (!job.real)
                    DjCard(
                      color: DJ.tealSoft,
                      border: Colors.transparent,
                      child: Row(
                        children: [
                          PulseDot(color: DJ.teal, size: 16),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: dj(13.5, color: DJ.teal, height: 1.4),
                                children: [
                                  TextSpan(
                                    text: job.real
                                        ? '${bids.length} artisan${bids.length == 1 ? '' : 's'}'
                                        : '${bids.length} of 9 artisans',
                                    style: dj(
                                      13.5,
                                      weight: 800,
                                      color: DJ.teal,
                                    ),
                                  ),
                                  TextSpan(
                                    text: job.real
                                        ? ' ${bids.length == 1 ? 'has' : 'have'} sent an estimate so far.'
                                        : ' have sent estimates. They’ve seen your ${[...media, 'description'].join(', ')}.',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  SizedBox(height: 12),
                  _JobSummary(job: job),
                  if (all > 1) ...[
                    SizedBox(height: 16),
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final s in [
                            'Recommended',
                            'Price',
                            'Rating',
                            if (job.real) 'Nearest',
                          ])
                            Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: DjChip(
                                s,
                                active: _sort == s,
                                onTap: () => setState(() => _sort = s),
                              ),
                            ),
                          Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: DjChip(
                              '4★ and up',
                              active: _fourUp,
                              icon: _fourUp ? Symbols.check_rounded : null,
                              onTap: () => setState(() => _fourUp = !_fourUp),
                            ),
                          ),
                          if (job.real)
                            DjChip(
                              'Pro only',
                              active: _proOnly,
                              icon: _proOnly ? Symbols.check_rounded : null,
                              onTap: () => setState(() => _proOnly = !_proOnly),
                            ),
                        ],
                      ),
                    ),
                    if (bids.length != all)
                      Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          '${bids.length} of $all shown',
                          style: dj(12.5, color: DJ.mute),
                        ),
                      ),
                    SizedBox(height: 4),
                  ],
                  SizedBox(height: 12),
                  for (var i = 0; i < bids.length; i++)
                    Rise(
                      key: ValueKey(bids[i].artisanId),
                      index: 0,
                      child: _BidCard(
                        bid: bids[i],
                        best:
                            _sort == 'Recommended' && i == 0 && bids.length > 1,
                      ),
                    ),
                  if (all == 0) ...[
                    SizedBox(height: 8),
                    Center(
                      child: Illo(
                        Img.illoWaiting,
                        height: 140,
                        icon: Symbols.hourglass_top_rounded,
                        tint: DJ.tealSoft,
                        iconColor: DJ.teal,
                      ),
                    ),
                    SizedBox(height: 12),
                    Center(
                      child: Text(
                        'Artisans are looking at your job…',
                        style: dj(14, weight: 650, color: DJ.mute),
                      ),
                    ),
                    SizedBox(height: 16),
                    Shimmer(),
                    SizedBox(height: 10),
                    Shimmer(),
                  ] else if (job.real) ...[
                    // More may come: a quiet line, not a placeholder card.
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          PulseDot(color: DJ.teal, size: 8),
                          SizedBox(width: 10),
                          Text(
                            'More estimates may still come in',
                            style: dj(13, color: DJ.mute),
                          ),
                        ],
                      ),
                    ),
                  ] else if (bids.length <
                      (biddersByCategory[job.category]?.length ?? 1)) ...[
                    Shimmer(height: 80),
                  ],
                  SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Symbols.info_rounded, size: 17, color: DJ.mute),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Estimates cover labour. Your artisan confirms the final fee after inspecting the job — you approve any change before work starts.',
                          style: dj(12.5, color: DJ.mute, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JobSummary extends StatelessWidget {
  const _JobSummary({required this.job});
  final Job job;
  @override
  Widget build(BuildContext context) {
    final cat = categoryById(job.category);
    return DjCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(cat.icon, size: 34, radius: 10),
              SizedBox(width: 10),
              Expanded(child: Text(cat.name, style: dj(15, weight: 750))),
              Pill(job.urgency, tone: PillTone.gold),
            ],
          ),
          SizedBox(height: 10),
          Text(job.desc, style: dj(14, height: 1.45)),
          if (job.real) ...[
            if (job.photos + job.voiceSec + job.videoSec > 0) ...[
              SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (job.videoSec > 0)
                    Pill(
                      'Video · 0:${job.videoSec.toString().padLeft(2, '0')}',
                      tone: PillTone.teal,
                    ),
                  if (job.voiceSec > 0)
                    Pill(
                      'Voice note · ${job.voiceSec ~/ 60}:${(job.voiceSec % 60).toString().padLeft(2, '0')}',
                      tone: PillTone.teal,
                    ),
                  if (job.photos > 0)
                    Pill(
                      '${job.photos} photo${job.photos == 1 ? '' : 's'}',
                      tone: PillTone.teal,
                    ),
                ],
              ),
            ],
          ] else ...[
            if (job.voiceSec > 0) ...[
              SizedBox(height: 10),
              RecordedClip(video: false, seconds: job.voiceSec),
            ],
            if (job.videoSec > 0) ...[
              SizedBox(height: 8),
              RecordedClip(video: true, seconds: job.videoSec),
            ],
          ],
        ],
      ),
    );
  }
}

class _BidCard extends StatelessWidget {
  const _BidCard({required this.bid, this.best = false});
  final Bid bid;
  final bool best;
  @override
  Widget build(BuildContext context) {
    final a = artisanById(bid.artisanId);
    void open() {
      context.read<JobStore>().pick(a.id);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => a.id.startsWith('live:')
              ? LiveArtisanProfileScreen(artisanKey: a.id)
              : ArtisanProfileScreen(),
        ),
      );
    }

    return DjCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (best) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: DJ.accentSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.workspace_premium_rounded,
                    size: 14,
                    fill: 1,
                    color: DJ.accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Best match for your job',
                    style: dj(12, weight: 700, color: DJ.accent),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Hero(
                tag: 'artisan-photo-${a.id}',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: PersonAvatar(
                    id: a.id,
                    initials: a.initials,
                    tone: a.tone,
                    size: 56,
                    square: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            a.name,
                            overflow: TextOverflow.ellipsis,
                            style: dj(16.5, weight: 750),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Symbols.verified_rounded,
                          size: 17,
                          fill: 1,
                          color: DJ.gold,
                        ),
                        if (livePro.contains(a.id)) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: DJ.gold,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'PRO',
                              style: dj(
                                10.5,
                                weight: 800,
                                color: const Color(0xFF1A1A1A),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          Symbols.star_rounded,
                          size: 14,
                          fill: 1,
                          color: DJ.gold,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            [
                              a.rating > 0
                                  ? a.rating.toStringAsFixed(1)
                                  : 'New on D-JOBS',
                              if (a.jobs > 0)
                                '${a.jobs} job${a.jobs == 1 ? '' : 's'}',
                              if (liveDistance[a.id] != null)
                                liveDistance[a.id]! < 1000
                                    ? '${liveDistance[a.id]} m away'
                                    : '${(liveDistance[a.id]! / 1000).toStringAsFixed(1)} km away',
                              if (a.nvti != null) a.nvti!,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: dj(12.5, color: DJ.mute),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: DJ.sand,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.schedule_rounded, size: 15, color: DJ.navy),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    bid.eta[0].toUpperCase() + bid.eta.substring(1),
                    style: dj(12.5, weight: 650),
                  ),
                ),
              ],
            ),
          ),
          if (bid.note != null) ...[
            const SizedBox(height: 10),
            Text(
              '“${bid.note}”',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Estimate · labour', style: dj(12, color: DJ.mute)),
                    Row(
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (c, a) => FadeTransition(
                            opacity: a,
                            child: SizeTransition(
                              sizeFactor: a,
                              axis: Axis.horizontal,
                              child: c,
                            ),
                          ),
                          child: Text(
                            '₵${bid.estimate}',
                            key: ValueKey(bid.estimate),
                            style: dj(24, weight: 800, tabular: true),
                          ),
                        ),
                        if (liveChanged.contains(bid.artisanId)) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: DJ.goldSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Changed',
                              style: dj(11, weight: 800, color: DJ.goldDeep),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              DjButton(
                'View & choose',
                expand: false,
                height: 44,
                onPressed: open,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shows whether this request really reached the D-JOBS server.
class _LiveBanner extends StatelessWidget {
  const _LiveBanner({required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    final store = context.watch<JobStore>();
    if (store.paymentWaiting) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DjCard(
          color: DJ.goldSoft,
          onTap: () => watchPayment(context, store.pendingPayment!),
          child: Row(
            children: [
              PulseDot(color: DJ.goldDeep, size: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: dj(13.5, color: DJ.goldInk, height: 1.35),
                    children: [
                      TextSpan(
                        text: 'Payment waiting\n',
                        style: dj(14, weight: 800, color: DJ.goldInk),
                      ),
                      TextSpan(
                        text:
                            '${store.pendingPayment!['message'] ?? 'Approve the prompt on your phone. We’re checking.'}',
                      ),
                    ],
                  ),
                ),
              ),
              Icon(Symbols.chevron_right_rounded, color: DJ.goldDeep),
            ],
          ),
        ),
      );
    }
    if (job.sending) {
      child = Row(
        key: const ValueKey('s'),
        children: [
          Spinner(size: 16, color: DJ.teal),
          const SizedBox(width: 10),
          Text(
            job.uploadTotal > 0 && job.uploadDone < job.uploadTotal
                ? 'Uploading ${job.uploadDone + 1} of ${job.uploadTotal}…'
                : 'Sending to D-JOBS…',
            style: dj(13.5, weight: 700),
          ),
        ],
      );
    } else if (job.serverRef != null) {
      child = Row(
        key: const ValueKey('ok'),
        children: [
          Icon(Symbols.cloud_done_rounded, color: DJ.teal, fill: 1, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: dj(13.5, height: 1.35),
                children: [
                  TextSpan(
                    text: 'Live on D-JOBS · ',
                    style: dj(13.5, weight: 800, color: DJ.teal),
                  ),
                  TextSpan(text: job.serverRef!, style: dj(13.5, weight: 800)),
                  TextSpan(
                    text: job.serverEstimates == 0
                        ? '\nWaiting for artisans nearby. Estimates will appear here.'
                        : '\n${job.serverEstimates} estimate${job.serverEstimates == 1 ? '' : 's'} received.',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else if (job.serverError != null) {
      final faceRequired = job.serverError!.startsWith('FACE_CHECK_REQUIRED');
      final faceWaiting = job.serverError!.startsWith('FACE_CHECK_IN_REVIEW');
      final faceRefused = job.serverError!.startsWith('FACE_CHECK_REFUSED');
      final faceAction = faceRequired || faceWaiting || faceRefused;
      child = Row(
        key: const ValueKey('err'),
        children: [
          Icon(
            faceWaiting
                ? Symbols.hourglass_top_rounded
                : faceRefused
                ? Symbols.error_rounded
                : Symbols.face_rounded,
            color: faceRefused ? DJ.red : DJ.goldDeep,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              job.serverError!,
              style: dj(13, color: DJ.navy, height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          DjButton(
            faceRequired ? 'Face check' : 'Try again',
            expand: false,
            height: 40,
            onPressed: faceWaiting || faceRefused
                ? null
                : () async {
                    if (faceRequired) {
                      final passed = await openFaceCheck(
                        context,
                        FaceCheckPurpose.booking,
                      );
                      if (!passed || !context.mounted) return;
                    }
                    await context.read<JobStore>().retrySend(
                      context.read<AuthStore>().address,
                    );
                  },
          ),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SizeTransition(sizeFactor: a, child: c),
        ),
        child: DjCard(key: ValueKey(child.key), child: child),
      ),
    );
  }
}
