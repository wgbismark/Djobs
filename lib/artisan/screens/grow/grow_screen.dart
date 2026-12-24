import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/screens/grow/plans_screen.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/profile/my_skills_screen.dart';
import 'package:djobs/artisan/screens/profile/profile_screen.dart';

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
            const _NotYet(
              icon: Symbols.work_history_rounded,
              title: 'Hires & shifts',
              text: 'Household work, shifts and full-time roles.',
            ),
            SectionLabel('Courses'),
            const _NotYet(
              icon: Symbols.school_rounded,
              title: 'Courses · NVTI & Ghana TVET',
              text: 'Training and certificates you can add to your card.',
            ),
          ],
        ),
      ),
    );
  }
}

/// Something D-JOBS doesn't offer yet: shown calmly, not tappable.
class _NotYet extends StatelessWidget {
  const _NotYet({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title, text;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: .72,
    child: DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          IconTile(icon, bg: DJ.sand, fg: DJ.mute),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: dj(15.5, weight: 750)),
                Text(text, style: dj(13, color: DJ.mute)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(999)),
                  child: Text('Currently not available', style: dj(11.5, weight: 750, color: DJ.goldInk)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
