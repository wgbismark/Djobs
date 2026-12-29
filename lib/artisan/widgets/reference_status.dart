import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:djobs/artisan/models/artisan_reference.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/support/support.dart';

/// Asks the server where the reference check stands (GET /artisans/me/reference).
/// Quiet on failure: what's on screen stays until the next answer.
Future<void> loadReference(BuildContext context) async {
  final DjobsApi api;
  try {
    api = context.read<DjobsApi>();
  } on ProviderNotFoundException {
    return;
  }
  final session = context.read<SessionStore>();
  if (session.me == null) return;
  try {
    session.setReference(await api.getMyReference().timeout(const Duration(seconds: 20)));
  } on ApiException catch (_) {
    // 404 on an older server, offline, or signed out: keep what we have.
  } on TimeoutException catch (_) {}
}

String _jobs(int n) => '$n job${n == 1 ? '' : 's'}';

/// Home: the red banner while the reference is needed, else the progress card
/// from day one until the partner manager has checked it. Nothing when the rule is off.
class ReferenceStatus extends StatefulWidget {
  const ReferenceStatus({super.key, this.load = true});

  /// Fetch on open and every 2 minutes (off in tests that set the state themselves).
  final bool load;

  @override
  State<ReferenceStatus> createState() => _ReferenceStatusState();
}

class _ReferenceStatusState extends State<ReferenceStatus> {
  Timer? _again;

  @override
  void initState() {
    super.initState();
    if (!widget.load) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadReference(context);
    });
    _again = Timer.periodic(const Duration(minutes: 2), (_) {
      if (mounted) loadReference(context);
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me;
    final r = me?.reference;
    final Widget child = r == null || !r.ruleOn
        ? const SizedBox(width: double.infinity, key: ValueKey('none'))
        : r.required
        ? ReferenceBanner(key: ValueKey('due-${r.entered}'), reference: r, managerName: me!.partnerManagerName, managerPhone: me.partnerManagerPhone)
        : r.showProgress
        ? _Progress(key: const ValueKey('progress'), r: r)
        : const SizedBox(width: double.infinity, key: ValueKey('done'));
    return AnimatedSize(
      duration: Duration(milliseconds: calm(context) ? 0 : 320),
      curve: DJ.sheetCurve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: calm(context) ? 0 : 320),
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0, -.06), end: Offset.zero).animate(a), child: c),
        ),
        child: child,
      ),
    );
  }
}

/// Red, not dismissible: new jobs are paused until the reference is checked.
class ReferenceBanner extends StatelessWidget {
  const ReferenceBanner({super.key, required this.reference, this.managerName = '', this.managerPhone = ''});
  final ArtisanReference reference;
  final String managerName, managerPhone;

  @override
  Widget build(BuildContext context) {
    final r = reference;
    final waiting = r.entered;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: DJ.redSoft,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: DJ.red.withValues(alpha: .45), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PopIn(
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: DJ.red, borderRadius: BorderRadius.circular(15)),
                      child: Icon(waiting ? Symbols.person_search_rounded : Symbols.contact_phone_rounded, color: Colors.white, fill: 1, size: 24),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(waiting ? 'Checking your reference' : 'Reference person needed', style: dj(16, weight: 850, color: DJ.red)),
                        const SizedBox(height: 4),
                        Text(
                          waiting
                              ? 'D-JOBS is checking your reference person${r.name == null ? '' : ', ${r.name}'}.'
                              : managerName.isEmpty && managerPhone.isEmpty
                              ? 'Give D-JOBS support the name and phone number of a reference person to keep getting new jobs.'
                              : 'Give your partner manager the name and phone number of a reference person to keep getting new jobs.',
                          style: dj(14, weight: 600, color: DJ.navy, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Symbols.pause_circle_rounded, size: 16, color: DJ.mute),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'New jobs are paused until it’s done. You can finish the jobs you already have.',
                      style: dj(12.5, color: DJ.mute, height: 1.35),
                    ),
                  ),
                ],
              ),
              if (!waiting) ...[
                const SizedBox(height: 12),
                if (managerPhone.isNotEmpty)
                  DjButton(
                    managerName.isEmpty ? 'Call your partner manager' : 'Call $managerName',
                    icon: Symbols.call_rounded,
                    height: 48,
                    variant: BtnVariant.danger,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      launchUrl(Uri.parse('tel:${managerPhone.replaceAll(RegExp(r'[^0-9+]'), '')}'));
                    },
                  )
                else if (managerName.isNotEmpty)
                  Text('Your partner manager: $managerName', style: dj(13, weight: 700, color: DJ.navy))
                else
                  DjButton(
                    'Call D-JOBS support',
                    icon: Symbols.support_agent_rounded,
                    height: 48,
                    variant: BtnVariant.danger,
                    onPressed: callSupport,
                  ),

              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({super.key, required this.r});
  final ArtisanReference r;

  @override
  Widget build(BuildContext context) {
    final done = r.jobsDone.clamp(0, r.afterJobs);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: DjCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(Symbols.how_to_reg_rounded, size: 44, radius: 14, bg: DJ.goldSoft, fg: DJ.goldDeep),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Reference person', style: dj(15.5, weight: 800)),
                      Text('$done of ${r.afterJobs} jobs done', style: dj(12.5, weight: 650, color: DJ.mute)),
                    ],
                  ),
                ),
                Text('${_jobs(r.left)} left', style: dj(12.5, weight: 800, color: DJ.goldInk)),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: r.afterJobs == 0 ? 0 : done / r.afterJobs),
                duration: Duration(milliseconds: calm(context) ? 0 : 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 7, backgroundColor: DJ.sand, color: DJ.gold),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Reference person: $done of ${r.afterJobs} jobs done. Before job ${r.afterJobs}, give your partner manager the name and phone number of someone who knows you well.',
              style: dj(13.5, color: DJ.navy, height: 1.45),
            ),
            if (r.entered) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Symbols.manage_search_rounded, size: 18, color: DJ.teal),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'D-JOBS is checking${r.name == null ? ' your reference person' : ' ${r.name}'}.',
                      style: dj(13, weight: 700, color: DJ.teal),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The job-done screen: how many jobs are left before the reference is needed.
class ReferenceJobsLeft extends StatefulWidget {
  const ReferenceJobsLeft({super.key, this.load = true});
  final bool load;
  @override
  State<ReferenceJobsLeft> createState() => _ReferenceJobsLeftState();
}

class _ReferenceJobsLeftState extends State<ReferenceJobsLeft> {
  @override
  void initState() {
    super.initState();
    // The job just finished: jobs_done has moved on.
    if (widget.load) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) loadReference(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.watch<SessionStore>().me?.reference;
    if (r == null || !r.showProgress) return const SizedBox.shrink();
    final now = r.left == 0;
    return Rise(
      child: Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: now ? DJ.redSoft : DJ.goldSoft, borderRadius: BorderRadius.circular(14)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Symbols.how_to_reg_rounded, size: 18, color: now ? DJ.red : DJ.goldInk),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                now
                    ? 'You need your reference now: give your partner manager the name and phone number of someone who knows you well.'
                    : '${_jobs(r.left)} left before you need your reference.',
                style: dj(13, weight: 700, color: now ? DJ.red : DJ.goldInk, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Profile: "Reference person: Ama Mensah, checked ✓" or "being checked".
class ReferenceProfileLine extends StatelessWidget {
  const ReferenceProfileLine({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.watch<SessionStore>().me?.reference;
    if (r == null || !r.ruleOn || !r.entered) return const SizedBox.shrink();
    return MoneyRow('Reference person', '${r.name ?? 'Given'}, ${r.checked ? 'checked ✓' : 'being checked'}');
  }
}
