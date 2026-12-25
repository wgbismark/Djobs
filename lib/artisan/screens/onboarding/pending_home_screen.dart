import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:djobs/core/auth/sides.dart';

import 'package:djobs/artisan/models/artisan_registration.dart';
import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class PendingArtisanHomeScreen extends StatefulWidget {
  const PendingArtisanHomeScreen({super.key});

  @override
  State<PendingArtisanHomeScreen> createState() =>
      _PendingArtisanHomeScreenState();
}

class _PendingArtisanHomeScreenState extends State<PendingArtisanHomeScreen> {
  Timer? _poll;
  bool _refreshing = false, _starting = false;
  String? _error;

  /// The face check as GET /me/face-check gives it (null until loaded / not on this server).
  String? _faceState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  String _apiMessage(ApiException error) =>
      error.fields.values.expand((messages) => messages).firstOrNull ??
      error.message;

  Future<void> _refresh() async {
    if (_refreshing || !mounted) return;
    final api = context.read<DjobsApi>();
    final session = context.read<SessionStore>();
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      Json? response;
      try {
        response = await api.getMyArtisanProfile();
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
      }
      if (!mounted) return;
      if (response == null) {
        // No artisan record: the account still says where the registration stands.
        final account = context.read<AccountStore>();
        await account.reloadUser();
        final u = account.user;
        if (u != null && mounted) session.applyAccountRegistration(u);
      } else {
        final artisan = response['artisan'];
        if (artisan is! Map) {
          throw const FormatException(
            'The server did not return your verification status.',
          );
        }
        final a = Map<String, dynamic>.from(artisan);
        if (a['register_again'] == null && response['register_again'] is Map) {
          a['register_again'] = response['register_again'];
        }
        if (a['registration'] == null && response['registration'] is Map) {
          a['registration'] = response['registration'];
        }
        session.updateFromServerProfile(a);
      }
      try {
        final r = await api.getFaceCheck();
        final d = r['data'] is Map ? r['data'] as Map : r;
        final latest = d['latest'] is Map ? d['latest'] as Map : null;
        final st = latest?['state'] ?? d['state'];
        if (mounted) setState(() => _faceState = st is String ? st : null);
      } on ApiException {
        // Older servers: no face check status.
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _apiMessage(e));
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _updateDocuments() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const KycScreen(resubmission: true),
      ),
    );
    if (mounted) unawaited(_refresh());
  }

  /// Not approved: go through registration again, with what they entered kept.
  Future<void> _startAgain() async {
    final go = await showDjSheet<bool>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: IconTile(
              Symbols.restart_alt_rounded,
              size: 56,
              bg: DJ.goldSoft,
              fg: DJ.goldDeep,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Register again?',
            textAlign: TextAlign.center,
            style: djDisplay(21, weight: 800),
          ),
          const SizedBox(height: 6),
          Text(
            'Same account and phone. Check your details, fix what was wrong and send your registration again. What you entered before is kept, so it’s quick.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute, height: 1.45),
          ),
          const SizedBox(height: 18),
          DjButton(
            'Register again',
            icon: Symbols.arrow_forward_rounded,
            onPressed: () => Navigator.pop(sheet, true),
          ),
          const SizedBox(height: 8),
          DjButton(
            'Not now',
            variant: BtnVariant.secondary,
            onPressed: () => Navigator.pop(sheet, false),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    // The face check comes first when the server says registration needs it (GET /me/face-check).
    final api = context.read<DjobsApi>();
    setState(() => _starting = true);
    var faceNeeded = false;
    try {
      final r = await api.getFaceCheck();
      final d = r['data'] is Map ? r['data'] as Map : r;
      final needed = d['needed_for'];
      faceNeeded = needed is Map && needed['registration'] == true;
    } on ApiException {
      // Can't tell now: the form asks for it when sending if it is needed.
    } finally {
      if (mounted) setState(() => _starting = false);
    }
    if (!mounted) return;
    String? card;
    if (faceNeeded) {
      final ok = await openFaceCheck(
        context,
        FaceCheckPurpose.registration,
        fullName: context.read<SessionStore>().me?.name,
        onGhanaCard: (c) => card = c,
      );
      if (!ok || !mounted) return; // backed out: stay here, nothing changed
    }
    context.read<SessionStore>().backToProfile(ghanaCard: card);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me!;
    final reg = me.registration;
    final needsInfo = reg != null
        ? reg.nextStep == ArtisanRegistration.sendMore
        : me.kycStatus == 'info_requested';
    final rejected = reg != null ? reg.notApproved : me.kycStatus == 'rejected';
    final makerApproved = reg != null
        ? reg.nextStep == ArtisanRegistration.wait &&
              (reg.state == 'maker_approved' || reg.state == 'approved')
        : me.kycStatus == 'maker_approved' || me.kycStatus == 'approved';
    // The server's message already carries the partner manager's reason.
    final detail = reg != null
        ? null
        : me.kycInfoRequest ?? me.kycDecisionReason;
    final canRegisterAgain = reg != null ? reg.canRegisterAgain : rejected;
    final step = reg?.nextStep;
    final faceWaiting = _faceState == 'review' || _faceState == 'checking';
    final faceDone = _faceState == 'passed' || _faceState == 'approved';
    final faceRefused = _faceState == 'rejected';
    final title = reg != null && reg.title.isNotEmpty
        ? reg.title
        : needsInfo
        ? 'One more step is needed'
        : rejected
        ? 'Your application needs attention'
        : makerApproved
        ? 'Final approval is underway'
        : 'Your profile is being reviewed';
    final message = reg != null && reg.message.isNotEmpty
        ? reg.message
        : needsInfo
        ? 'Our team needs more information before they can finish reviewing your profile.'
        : rejected
        ? 'You can fix your details and send your registration again.'
        : makerApproved
        ? 'The review is complete. A separate checker must confirm your profile before jobs and payouts unlock.'
        : 'Your documents are with the verification team. You can explore your artisan home while they review them.';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: DJ.paper,
        body: SafeArea(
          child: Column(
            children: [
              TopBar(
                title: 'Artisan home',
                sub: 'Limited access while in review',
                trailing: IconBtn(
                  Symbols.logout_rounded,
                  onTap: () =>
                      unawaited(context.read<SessionStore>().signOut()),
                  color: DJ.mute,
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: DJ.teal,
                  onRefresh: () => refreshArtisan(context),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                    children: [
                      Reveal(
                        child: Text(
                          'Welcome, ${me.first}.',
                          style: djDisplay(30, weight: 850),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Reveal(
                        index: 1,
                        child: Text(
                          rejected ? 'Here is where your registration stands.' : 'Your artisan profile is set up. Job requests and payouts unlock after final verification.',
                          style: dj(15, color: DJ.mute, height: 1.5),
                        ),
                      ),
                      const SizedBox(height: 22),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [DJ.brandNavy, DJ.ink],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: DJ.ink.withValues(alpha: .18),
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Symbols.shield_person_rounded,
                                  color: DJ.gold,
                                  size: 28,
                                ),
                                const SizedBox(width: 12),
                                const Spacer(),
                                Flexible(
                                  flex: 8,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: DJ.gold.withValues(alpha: .16),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Text(
                                        needsInfo
                                            ? 'ACTION NEEDED'
                                            : step ==
                                                  ArtisanRegistration
                                                      .contactSupport
                                            ? 'CONTACT SUPPORT'
                                            : rejected
                                            ? 'NOT APPROVED'
                                            : makerApproved
                                            ? 'FINAL CHECK'
                                            : 'IN REVIEW',
                                        style: dj(
                                          11,
                                          weight: 800,
                                          color: DJ.gold,
                                          spacing: .7,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            AnimatedSwitcher(
                              duration: Duration(
                                milliseconds: calm(context) ? 0 : 320,
                              ),
                              switchInCurve: Curves.easeOutCubic,
                              layoutBuilder: (current, previous) => Stack(
                                alignment: Alignment.topLeft,
                                children: [...previous, ?current],
                              ),
                              transitionBuilder: (c, a) => FadeTransition(
                                opacity: a,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, .06),
                                    end: Offset.zero,
                                  ).animate(a),
                                  child: c,
                                ),
                              ),
                              child: Column(
                                key: ValueKey('$title|$message'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: djDisplay(
                                      23,
                                      color: DJ.cream,
                                      weight: 800,
                                      height: 1.12,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    message,
                                    style: dj(
                                      14,
                                      color: DJ.cream.withValues(alpha: .78),
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (detail != null && detail.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: DJ.cream.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  detail,
                                  style: dj(13, color: DJ.cream, height: 1.4),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Reveal(
                        index: 2,
                        child: _Progress(
                          steps: [
                            (
                              Symbols.person_check_rounded,
                              'Profile sent',
                              'Your services, skills and details',
                              _Stage.done,
                            ),
                            (
                              Symbols.face_rounded,
                              'Face check',
                              faceDone
                                  ? 'Checked'
                                  : faceWaiting
                                  ? 'Waiting for approval. We’ll SMS you.'
                                  : faceRefused
                                  ? 'Not accepted. Contact D-JOBS support.'
                                  : _faceState == null
                                  ? 'Done when you sent your documents'
                                  : 'Needed before your documents are reviewed',
                              faceDone || _faceState == null
                                  ? _Stage.done
                                  : faceWaiting
                                  ? _Stage.now
                                  : faceRefused
                                  ? _Stage.problem
                                  : _Stage.todo,
                            ),
                            (
                              Symbols.description_rounded,
                              'Documents',
                              needsInfo
                                  ? (faceWaiting
                                        ? 'Update them after your face check result'
                                        : 'Update the items above')
                                  : rejected
                                  ? 'Not approved'
                                  : makerApproved
                                  ? 'Approved'
                                  : 'Your partner manager is reviewing them',
                              needsInfo
                                  ? (faceWaiting ? _Stage.todo : _Stage.problem)
                                  : rejected
                                  ? _Stage.problem
                                  : makerApproved
                                  ? _Stage.done
                                  : _Stage.now,
                            ),
                            (
                              Symbols.verified_rounded,
                              'Final approval',
                              makerApproved
                                  ? 'A last check, then jobs unlock'
                                  : 'Then jobs and payouts unlock',
                              makerApproved ? _Stage.now : _Stage.todo,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      DjCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your profile', style: dj(16, weight: 800)),
                            const SizedBox(height: 12),
                            _ProfileRow(
                              icon: Symbols.work_rounded,
                              label: me.trades.length > 1
                                  ? 'Services'
                                  : 'Service',
                              value: me.trades.isEmpty
                                  ? me.trade
                                  : me.trades.map((t) => t.name).join(', '),
                            ),
                            const SizedBox(height: 10),
                            _ProfileRow(
                              icon: Symbols.location_on_rounded,
                              label: 'Work areas',
                              value: me.areas.isEmpty
                                  ? 'Not added'
                                  : me.areas.join(', '),
                            ),
                            const SizedBox(height: 10),
                            _ProfileRow(
                              icon: Symbols.schedule_rounded,
                              label: 'Experience',
                              value:
                                  '${me.years} year${me.years == 1 ? '' : 's'}',
                            ),
                            if (me.partnerManagerName.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _ProfileRow(
                                icon: Symbols.support_agent_rounded,
                                label: 'Partner manager',
                                value:
                                    me.partnerManagerName +
                                    (me.partnerManagerCode.isEmpty
                                        ? ''
                                        : ' · ${me.partnerManagerCode}'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_error != null) ErrorBanner(_error!),
                      if (needsInfo && faceWaiting)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: DJ.goldSoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(Symbols.schedule_rounded, color: DJ.goldInk),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Face check waiting for approval. We’ll SMS you.',
                                  style: dj(
                                    13,
                                    color: DJ.goldInk,
                                    weight: 650,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (canRegisterAgain) ...[
                        PopIn(
                          child: DjButton(
                            'Register again',
                            variant: BtnVariant.gold,
                            icon: Symbols.restart_alt_rounded,
                            loading: _starting,
                            onPressed: _starting || _refreshing
                                ? null
                                : _startAgain,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      DjButton(
                        needsInfo && !faceWaiting
                            ? (reg != null
                                  ? 'Send what was asked'
                                  : 'Update documents')
                            : 'Refresh status',
                        variant: canRegisterAgain
                            ? BtnVariant.secondary
                            : BtnVariant.gold,
                        icon: needsInfo && !faceWaiting
                            ? Symbols.upload_rounded
                            : Symbols.refresh_rounded,
                        loading: _refreshing,
                        onPressed: needsInfo && !faceWaiting
                            ? _updateDocuments
                            : _refresh,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          'This limited home does not accept jobs or initiate payouts.',
                          textAlign: TextAlign.center,
                          style: dj(12.5, color: DJ.mute, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 19, color: DJ.teal),
      const SizedBox(width: 10),
      SizedBox(
        width: 90,
        child: Text(label, style: dj(13, color: DJ.mute)),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.end,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: dj(13, weight: 650),
        ),
      ),
    ],
  );
}

enum _Stage { done, now, todo, problem }

/// Where the application is: each step with a tick, a pulse for "now", or a warning.
class _Progress extends StatelessWidget {
  const _Progress({required this.steps});
  final List<(IconData, String, String, _Stage)> steps;

  @override
  Widget build(BuildContext context) => DjCard(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your progress', style: dj(16, weight: 800)),
        const SizedBox(height: 14),
        for (final (i, (icon, title, sub, stage)) in steps.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 34,
                  child: Column(
                    children: [
                      _Dot(stage: stage, icon: icon),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            color: stage == _Stage.done ? DJ.teal : DJ.line,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16, top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: dj(
                            14.5,
                            weight: 800,
                            color: stage == _Stage.todo ? DJ.mute : DJ.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          style: dj(
                            12.5,
                            height: 1.35,
                            weight: 600,
                            color: switch (stage) {
                              _Stage.problem => DJ.red,
                              _Stage.now => DJ.goldInk,
                              _ => DJ.mute,
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.stage, required this.icon});
  final _Stage stage;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, ic) = switch (stage) {
      _Stage.done => (DJ.teal, DJ.white, Symbols.check_rounded),
      _Stage.now => (DJ.gold, DJ.brandNavy, Symbols.schedule_rounded),
      _Stage.problem => (DJ.red, DJ.white, Symbols.priority_high_rounded),
      _Stage.todo => (DJ.sand, DJ.mute, icon),
    };
    final dot = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(ic, size: 17, color: fg, fill: 1),
    );
    if (stage != _Stage.now || calm(context)) return dot;
    // A soft pulse on the step that's happening now.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1400),
      builder: (_, v, child) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: DJ.gold.withValues(alpha: .45 * (1 - v)),
              blurRadius: 2,
              spreadRadius: 8 * v,
            ),
          ],
        ),
        child: child,
      ),
      child: dot,
    );
  }
}
