import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/rules.dart';
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/screens/grow/plans_screen.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/profile/my_skills_screen.dart';
import 'package:djobs/artisan/screens/profile/profile_screen.dart';
import 'package:djobs/artisan/screens/grow/work_opportunities_screen.dart';

class GrowScreen extends StatelessWidget {
  const GrowScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WorkStore>();
    final me = context.watch<SessionStore>().me!;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
          children: [
            Transform.translate(offset: const Offset(-14, 0), child: TopBar(title: 'Grow')),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B07A), Color(0xFF0A7D57)]),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('YOUR CERTIFICATE', style: dj(11, weight: 850, color: DJ.gold, spacing: .1)),
                        const SizedBox(height: 6),
                        Text('NVTI Grade I · Plumbing', style: dj(19, weight: 850, color: DJ.cream)),
                        const SizedBox(height: 4),
                        Text('Verified with NVTI · shown on your card', style: dj(13, color: DJ.cream.withValues(alpha: .8))),
                      ],
                    ),
                  ),
                  Icon(Symbols.workspace_premium_rounded, size: 52, fill: 1, color: DJ.gold),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DjCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MySkillsScreen())),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconTile(Symbols.construction_rounded, size: 40),
                        const SizedBox(height: 10),
                        Text('My skills', style: dj(15, weight: 800)),
                        Text(
                          '${me.skills.length} live${me.pendingSkills.isEmpty ? '' : ' · ${me.pendingSkills.length} in review'}',
                          style: dj(12.5, color: DJ.mute),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DjCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconTile(Symbols.badge_rounded, size: 40, bg: DJ.goldSoft, fg: DJ.goldDeep),
                        const SizedBox(height: 10),
                        Text('My card', style: dj(15, weight: 800)),
                        Text(me.regId, style: djMono(12, color: DJ.mute)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DjCard(
              onTap: () => djPush(context, const PlansScreen()),
              child: Row(
                children: [
                  IconTile(Symbols.rocket_launch_rounded),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Plans', style: dj(15.5, weight: 750)),
                        Text(w.plans.isEmpty ? 'Artisan Pro and Market Pro' : w.plans.map((p) => p.label).join(', '), style: dj(13, color: DJ.mute)),
                      ],
                    ),
                  ),
                  Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                ],
              ),
            ),
            const SizedBox(height: 10),
            DjCard(
              onTap: () => djPush(context, const WorkOpportunitiesScreen()),
              child: Row(
                children: [
                  IconTile(Symbols.work_history_rounded, bg: DJ.goldSoft, fg: DJ.goldDeep),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hires & shifts', style: dj(15.5, weight: 750)),
                        Text('Household work, shifts and full-time roles', style: dj(13, color: DJ.mute)),
                      ],
                    ),
                  ),
                  Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                ],
              ),
            ),
            SectionLabel('Courses · NVTI & Ghana TVET'),
            for (final c in w.courses)
              DjCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Pill(
                          c.org,
                          tone: c.org == 'D-JOBS'
                              ? PillTone.navy
                              : c.org == 'NVTI'
                              ? PillTone.gold
                              : PillTone.teal,
                        ),
                        const Spacer(),
                        if (c.badge != null)
                          Row(
                            children: [
                              Icon(Symbols.military_tech_rounded, size: 16, color: DJ.goldDeep, fill: 1),
                              const SizedBox(width: 4),
                              Text(c.badge!, style: dj(12, weight: 700, color: DJ.goldInk)),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(c.title, style: dj(15.5, weight: 800)),
                    const SizedBox(height: 2),
                    Text('${c.len} · ${c.cost}', style: dj(12.5, color: DJ.mute)),
                    const SizedBox(height: 12),
                    if (c.progress == 0)
                      DjButton('Enrol', height: 42, variant: BtnVariant.secondary, onPressed: () => w.enrol(c))
                    else if (c.progress >= 1)
                      Row(
                        children: [
                          Icon(Symbols.check_circle_rounded, fill: 1, color: DJ.teal, size: 20),
                          const SizedBox(width: 6),
                          Text('Completed · badge earned', style: dj(13.5, weight: 750, color: DJ.teal)),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(end: c.progress),
                              duration: const Duration(milliseconds: 800),
                              builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: DJ.sand, color: DJ.teal),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${(c.progress * 100).round()}% complete', style: dj(12.5, weight: 650, color: DJ.teal)),
                        ],
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Text(
              'Certificates are verified with the institution and added to your profile and card. ${cedi(0)} hidden fees.',
              style: dj(12.5, color: DJ.mute, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}
