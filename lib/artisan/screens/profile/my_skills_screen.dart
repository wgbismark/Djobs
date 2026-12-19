import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/artisan/widgets/skill_picker.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';

class MySkillsScreen extends StatefulWidget {
  const MySkillsScreen({super.key});
  @override
  State<MySkillsScreen> createState() => _MySkillsScreenState();
}

class _MySkillsScreenState extends State<MySkillsScreen> {
  late final me = context.read<SessionStore>().me!;
  late final Set<String> _skills = {...me.skills};
  late final List<String> _pending = [...me.pendingSkills];

  @override
  Widget build(BuildContext context) {
    final cat = trades.firstWhere((t) => t.$1 == me.trade, orElse: () => trades.first).$2;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'My skills', sub: 'Used to match you to customer requests', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                children: [
                  if (_pending.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Symbols.pending_rounded, color: DJ.goldDeep),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${_pending.length} new skill${_pending.length == 1 ? '' : 's'} in review. You already get matched for them, shown to customers with a NEW tag.',
                              style: dj(13, color: DJ.goldInk, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  SkillPicker(
                    category: cat,
                    selected: _skills,
                    pending: _pending,
                    onToggle: (id) => setState(() => _skills.contains(id) ? _skills.remove(id) : _skills.add(id)),
                    onAddPending: (n) => setState(() => _pending.add(n)),
                    onRemovePending: (n) => setState(() => _pending.remove(n)),
                  ),
                ],
              ),
            ),
            FooterBar(
              child: DjButton(
                'Save skills',
                onPressed: () {
                  context.read<SessionStore>().updateSkills(_skills.toList(), _pending);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
