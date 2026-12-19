import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Skill chips for a category, search, and "Add as a new skill" (spec §6.3).
class SkillPicker extends StatefulWidget {
  const SkillPicker({
    super.key,
    required this.category,
    required this.selected,
    required this.pending,
    required this.onToggle,
    required this.onAddPending,
    required this.onRemovePending,
    this.availableSkills,
    this.availableCategories,
  });
  final String category;
  final Set<String> selected;
  final List<String> pending;
  final ValueChanged<String> onToggle, onAddPending, onRemovePending;
  final List<Skill>? availableSkills;
  final List<ServiceCategory>? availableCategories;

  @override
  State<SkillPicker> createState() => _SkillPickerState();
}

class _SkillPickerState extends State<SkillPicker> {
  final _q = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final list = (widget.availableSkills ?? skillDb)
        .where(
          (s) =>
              !s.pending &&
              (q.isEmpty
                  // A list the screen already narrowed to the chosen trades is shown whole.
                  ? (widget.availableSkills != null || s.cat == widget.category)
                  : s.name.toLowerCase().contains(q) ||
                        s.kw.any((k) => k.contains(q))),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DjInput(
          controller: _q,
          hint: 'Search skills, e.g. “borehole”',
          prefixIcon: Symbols.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in list)
              DjChip(
                s.name,
                active: widget.selected.contains(s.id),
                icon: widget.selected.contains(s.id)
                    ? Symbols.check_rounded
                    : null,
                onTap: () => widget.onToggle(s.id),
              ),
            for (final p in widget.pending)
              Tap(
                onTap: () => widget.onRemovePending(p),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: DJ.goldSoft,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: DJ.gold, width: 1.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(p, style: dj(14, weight: 650, color: DJ.goldInk)),
                      const SizedBox(width: 6),
                      Text(
                        'NEW',
                        style: dj(10, weight: 850, color: DJ.goldDeep),
                      ),
                      const SizedBox(width: 4),
                      Icon(Symbols.close_rounded, size: 15, color: DJ.goldInk),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (q.length >= 3 && list.every((s) => s.name.toLowerCase() != q)) ...[
          const SizedBox(height: 12),
          Tap(
            onTap: () => _addSheet(context, _q.text.trim()),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DJ.tealSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Symbols.add_circle_rounded, color: DJ.teal, fill: 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Add “${_q.text.trim()}” as a new skill',
                      style: dj(14, weight: 700, color: DJ.teal),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _addSheet(BuildContext context, String name) {
    final n = TextEditingController(
      text: name[0].toUpperCase() + name.substring(1),
    );
    final kw = TextEditingController();
    var cat = widget.category;
    final categoryOptions = widget.availableCategories ?? categories;
    showDjSheet(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add a new skill', style: dj(20, weight: 800)),
            const SizedBox(height: 6),
            Text(
              'You can use it for matching straight away. Our team reviews new skills within 48 hours.',
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
            const SizedBox(height: 16),
            DjField(
              label: 'Skill name',
              child: DjInput(controller: n, onChanged: (_) => set(() {})),
            ),
            DjField(
              label: 'Closest category',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in categoryOptions)
                    DjChip(
                      c.name,
                      active: cat == c.id,
                      onTap: () => set(() => cat = c.id),
                    ),
                ],
              ),
            ),
            DjField(
              label: 'Words customers might use',
              helper: 'Separate with commas, e.g. borehole, no water, pump',
              child: DjInput(
                controller: kw,
                hint: 'borehole, drilling, no water',
              ),
            ),
            DjButton(
              'Add skill',
              icon: Symbols.add_rounded,
              onPressed: n.text.trim().length >= 3
                  ? () {
                      widget.onAddPending(n.text.trim());
                      _q.clear();
                      Navigator.pop(ctx);
                      setState(() {});
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
