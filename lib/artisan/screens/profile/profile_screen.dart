import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/screens/profile/edit_work_screen.dart';
import 'package:djobs/core/account/account_tools.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/auth/sides.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/state/role_store.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/state/theme_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/cases/cases.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/profile/my_skills_screen.dart';

/// My card, registry details, appearance and sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me;
    if (me == null) return const Scaffold();
    final card = me.ghanaCard.isEmpty
        ? '—'
        : '${me.ghanaCard.substring(0, 6)}•••••-${me.ghanaCard.substring(me.ghanaCard.length - 1)}';
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(color: DJ.teal,  onRefresh: () => refreshArtisan(context), child: ListView(
physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          children: [
            Transform.translate(
              offset: const Offset(-20, 0),
              child: TopBar(
                title: 'My card',
                onBack: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(height: 6),
            ProCard(
              id: me.id,
              name: me.name,
              initials: me.initials,
              trade: me.trade,
              regId: me.regId,
              tone: DJ.brandTeal,
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                'Show this card to customers on arrival. They can scan the QR to check you.',
                textAlign: TextAlign.center,
                style: dj(12.5, color: DJ.mute),
              ),
            ),
            SectionLabel('Registry details'),
            DjCard(
              child: Column(
                children: [
                  MoneyRow('Registry ID', me.regId),
                  MoneyRow('Trade', me.trade),
                  MoneyRow('Ghana Card', card),
                  MoneyRow('Service areas', me.areas.take(3).join(', ')),
                  MoneyRow('Experience', '${me.years} years'),
                  MoneyRow('Status', 'Verified'),
                ],
              ),
            ),
            if (context.watch<AccountStore>().user != null) ...[
              SectionLabel('What customers say'),
              _Reviews(me: me),
            ],
            const SizedBox(height: 12),
            DjCard(
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const MySkillsScreen())),
              child: Row(
                children: [
                  IconTile(Symbols.construction_rounded, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('My skills', style: dj(15, weight: 700)),
                  ),
                  Text(
                    '${me.skills.length + me.pendingSkills.length}',
                    style: dj(14, weight: 700, color: DJ.mute),
                  ),
                  Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const _Appearance(),
            const SizedBox(height: 20),
            DjButton(
              'Problems I reported',
              variant: BtnVariant.secondary,
              icon: Symbols.flag_rounded,
              onPressed: () =>
                  djPush(context, const CaseListScreen(side: CaseSide.artisan)),
            ),
            const SizedBox(height: 10),
            if (context.watch<AccountStore>().user != null) ...[
              DjButton('My services, skills & areas', variant: BtnVariant.secondary, icon: Symbols.handyman_rounded, onPressed: () => djPush(context, const EditWorkScreen())),
              const SizedBox(height: 10),
              if (me.pendingChange != null) ...[_PendingChange(change: me.pendingChange!), const SizedBox(height: 10)]
              else DjButton('Change my name, Ghana Card or MoMo', variant: BtnVariant.secondary, icon: Symbols.badge_rounded, onPressed: () async {
                await djPush(context, const DetailChangeScreen());
                if (!context.mounted) return;
                try {
                  final p = (await context.read<DjobsApi>().getMyArtisanProfile())['artisan'] as Json?;
                  if (context.mounted) context.read<SessionStore>().setPendingChange(p?['pending_detail_change'] as Json?);
                } on ApiException catch (_) {}
              }),
              const SizedBox(height: 10),
            ],
            DjButton('Help & support', variant: BtnVariant.secondary, icon: Symbols.support_agent_rounded, onPressed: () => djPush(context, const HelpScreen(artisan: true))),
            const SizedBox(height: 10),
            DjButton(
              'Use D-JOBS as someone else',
              variant: BtnVariant.secondary,
              icon: Symbols.swap_horiz_rounded,
              onPressed: () => context.read<RoleStore>().clear(),
            ),
            const SizedBox(height: 10),
            DjButton(
              'Sign out',
              variant: BtnVariant.danger,
              icon: Symbols.logout_rounded,
              onPressed: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                unawaited(context.read<SessionStore>().signOut());
              },
            ),
            if (context.watch<AccountStore>().user != null)
              Center(
                child: Tap(
                  onTap: () => djPush(context, CloseAccountScreen(onClosed: () => context.read<SessionStore>().signOut())),
                  child: Padding(padding: const EdgeInsets.all(12), child: Text('Close my account', style: dj(13.5, weight: 650, color: DJ.mute))),
                ),
              ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                'D-JOBS Artisan · v0.1 demo',
                style: dj(12, color: DJ.faint),
              ),
            ),
          ],
        )),
      ),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance();
  @override
  Widget build(BuildContext context) {
    final store = context.watch<ThemeStore>();
    const modes = [
      (ThemeMode.system, Symbols.contrast_rounded, 'System'),
      (ThemeMode.light, Symbols.light_mode_rounded, 'Light'),
      (ThemeMode.dark, Symbols.dark_mode_rounded, 'Dark'),
    ];
    final idx = modes.indexWhere((m) => m.$1 == store.mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'APPEARANCE',
            style: dj(12.5, weight: 750, color: DJ.mute, spacing: .08),
          ),
        ),
        Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: DJ.sand,
            borderRadius: BorderRadius.circular(16),
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / modes.length;
              return Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutBack,
                    left: w * idx,
                    top: 0,
                    bottom: 0,
                    width: w,
                    child: Container(
                      decoration: BoxDecoration(
                        color: DJ.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: DJ.lift(),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final m in modes)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.read<ThemeStore>().set(m.$1),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  m.$2,
                                  size: 18,
                                  fill: store.mode == m.$1 ? 1 : 0,
                                  color: store.mode == m.$1 ? DJ.navy : DJ.mute,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  m.$3,
                                  style: dj(
                                    13.5,
                                    weight: store.mode == m.$1 ? 750 : 600,
                                    color: store.mode == m.$1
                                        ? DJ.navy
                                        : DJ.mute,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// A name, Ghana Card or MoMo change waiting for D-JOBS staff, with a way to take it back.
class _PendingChange extends StatefulWidget {
  const _PendingChange({required this.change});
  final Json change;
  @override
  State<_PendingChange> createState() => _PendingChangeState();
}

class _PendingChangeState extends State<_PendingChange> {
  bool _busy = false;

  Future<void> _withdraw() async {
    setState(() => _busy = true);
    try {
      final r = await context.read<DjobsApi>().withdrawDetailChange('${widget.change['id']}');
      if (!mounted) return;
      context.read<SessionStore>().setPendingChange((r['artisan'] as Json?)?['pending_detail_change'] as Json?);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = (widget.change['proposed'] as Map?) ?? const {};
    final parts = [
      if (p['full_name'] != null) 'Name → ${p['full_name']}',
      if (p['ghana_card_no'] != null) 'Ghana Card → ${p['ghana_card_no']}',
      if (p['momo'] is Map) 'MoMo → ${(p['momo'] as Map)['number']}',
    ];
    return DjCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(Symbols.hourglass_top_rounded, color: DJ.gold, fill: 1),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Waiting for D-JOBS to approve', style: dj(14.5, weight: 750)),
                const SizedBox(height: 2),
                Text(parts.join('\n'), style: dj(13, color: DJ.mute, height: 1.4)),
                Text('You’ll get an SMS when it’s done.', style: dj(12.5, color: DJ.mute)),
              ],
            ),
          ),
          TextButton(onPressed: _busy ? null : _withdraw, child: Text(_busy ? '…' : 'Withdraw')),
        ],
      ),
    );
  }
}

/// The artisan's own rating and latest reviews, as customers see them.
class _Reviews extends StatelessWidget {
  const _Reviews({required this.me});
  final ArtisanProfile me;
  @override
  Widget build(BuildContext context) {
    final total = me.ratingsCount;
    if (total == 0) {
      return DjCard(
        child: Row(
          children: [
            Icon(Symbols.reviews_rounded, color: DJ.gold, fill: 1),
            const SizedBox(width: 12),
            Expanded(child: Text('No reviews yet. Customers rate you after each job, and their reviews show here.', style: dj(13.5, color: DJ.mute, height: 1.4))),
          ],
        ),
      );
    }
    return DjCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text((me.rating ?? 0).toStringAsFixed(1), style: djDisplay(36)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (var s = 5; s >= 1; s--)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                        child: Row(
                          children: [
                            SizedBox(width: 12, child: Text('$s', style: dj(11, color: DJ.mute))),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: (me.ratingBreakdown['$s'] ?? 0) / total,
                                  minHeight: 5,
                                  color: DJ.gold,
                                  backgroundColor: DJ.line,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Text('$total rating${total == 1 ? '' : 's'} · ${me.jobsDone ?? 0} job${me.jobsDone == 1 ? '' : 's'} done', style: dj(12.5, color: DJ.mute)),
          for (final r in me.reviews.take(5)) ...[
            Divider(height: 22, color: DJ.line),
            Row(
              children: [
                for (var i = 0; i < 5; i++) Icon(Symbols.star_rounded, size: 15, fill: i < ((r['rating'] as num?) ?? 0) ? 1 : 0, color: DJ.gold),
                const SizedBox(width: 8),
                Expanded(child: Text('${r['service'] ?? ''}${r['date'] != null ? ' · ${r['date']}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12, color: DJ.mute))),
              ],
            ),
            if ((r['review'] as String?)?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 4),
              Text('“${r['review']}”', style: dj(13.5, height: 1.45)),
            ],
            if ((r['tags'] as List?)?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final t in r['tags'] as List) Pill('$t', tone: PillTone.neutral)]),
            ],
          ],
        ],
      ),
    );
  }
}
