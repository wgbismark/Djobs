import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/models/registration_options.dart';
import 'package:djobs/artisan/models/trade_pick.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// "What work do you do?": the artisan's trades (1 to 5, the first is the main one), each
/// with the skills they do under it. Used at registration and when editing the profile.
class TradeSkillsPicker extends StatelessWidget {
  const TradeSkillsPicker({
    super.key,
    required this.options,
    required this.picks,
    required this.onChanged,
    this.skillNames = const {},
    this.pendingCodes = const {},
    this.showErrors = false,
  });

  final ArtisanRegistrationOptions options;
  final List<TradePick> picks;
  final ValueChanged<List<TradePick>> onChanged;

  /// Names for skill codes that aren't in the list (e.g. suggestions waiting for approval).
  final Map<String, String> skillNames;

  /// Skill codes still waiting for approval.
  final Set<String> pendingCodes;
  final bool showErrors;

  TradeOption _option(String code) =>
      options.trade(code) ?? TradeOption(code, tradeName(code), const []);

  String _skillName(TradeOption t, String code) =>
      t.skill(code)?.name ?? skillNames[code] ?? code;

  List<TradePick> get _copy => [for (final p in picks) p.copy()];

  Future<void> _edit(
    BuildContext context,
    String code, {
    String? preselect,
  }) async {
    final at = picks.indexWhere((p) => p.trade == code);
    if (at < 0 && picks.length >= TradePick.maxTrades) return;
    final start = at >= 0 ? picks[at].copy() : TradePick(code);
    if (preselect != null && !start.skills.contains(preselect)) {
      start.skills.add(preselect);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await Navigator.of(context).push<_EditResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TradeSkillsScreen(
          trade: _option(code),
          pick: start,
          isNew: at < 0,
          isMain: at == 0 || (at < 0 && picks.isEmpty),
          skillNames: skillNames,
          pendingCodes: pendingCodes,
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    final next = _copy;
    final i = next.indexWhere((p) => p.trade == code);
    if (result.remove) {
      if (i >= 0) next.removeAt(i);
    } else if (result.pick != null && result.pick!.valid) {
      if (i >= 0) {
        next[i] = result.pick!;
      } else if (next.length < TradePick.maxTrades) {
        next.add(result.pick!);
      }
    }
    onChanged(next);
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _add(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await Navigator.of(context).push<(String, String?)>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TradeChooserScreen(options: options, picks: picks),
      ),
    );
    if (choice == null || !context.mounted) return;
    await _edit(context, choice.$1, preselect: choice.$2);
  }

  Future<void> _remove(BuildContext context, TradePick pick) async {
    final t = _option(pick.trade);
    final ok = await showDjSheet<bool>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(t.icon, size: 56)),
          const SizedBox(height: 12),
          Text(
            'Remove ${t.name}?',
            textAlign: TextAlign.center,
            style: djDisplay(20, weight: 800),
          ),
          const SizedBox(height: 6),
          Text(
            'You can add it again later.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 18),
          DjButton(
            'Yes, remove it',
            variant: BtnVariant.secondary,
            onPressed: () => Navigator.pop(sheet, true),
          ),
          const SizedBox(height: 8),
          DjButton('Keep it', onPressed: () => Navigator.pop(sheet, false)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    unawaited(HapticFeedback.lightImpact());
    onChanged(_copy..removeWhere((p) => p.trade == pick.trade));
  }

  void _makeMain(TradePick pick) {
    unawaited(HapticFeedback.selectionClick());
    final next = _copy;
    final i = next.indexWhere((p) => p.trade == pick.trade);
    if (i <= 0) return;
    next.insert(0, next.removeAt(i));
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final full = picks.length >= TradePick.maxTrades;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: Duration(milliseconds: calm(context) ? 0 : 260),
          child: picks.isEmpty
              ? _StartCard(
                  key: const ValueKey('start'),
                  options: options,
                  error: showErrors,
                  onSearch: () => _add(context),
                  onTrade: (code) => _edit(context, code),
                )
              : Column(
                  key: const ValueKey('list'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, p) in picks.indexed)
                      Padding(
                        key: ValueKey('card-${p.trade}'),
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Reveal(
                          index: i,
                          child: _TradeCard(
                            trade: _option(p.trade),
                            pick: p,
                            main: i == 0,
                            nameOf: (code) =>
                                _skillName(_option(p.trade), code),
                            pendingCodes: pendingCodes,
                            onEdit: () => _edit(context, p.trade),
                            onRemove: () => _remove(context, p),
                            onMakeMain: i == 0 ? null : () => _makeMain(p),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        if (picks.isNotEmpty)
          _AddTradeButton(
            count: picks.length,
            full: full,
            onTap: full ? null : () => _add(context),
          ),
      ],
    );
  }
}

class _EditResult {
  const _EditResult(this.pick) : remove = false;
  const _EditResult.remove() : pick = null, remove = true;
  final TradePick? pick;
  final bool remove;
}

/// Before anything is picked: a search box and the trades as big buttons.
class _StartCard extends StatelessWidget {
  const _StartCard({
    super.key,
    required this.options,
    required this.error,
    required this.onSearch,
    required this.onTrade,
  });
  final ArtisanRegistrationOptions options;
  final bool error;
  final VoidCallback onSearch;
  final ValueChanged<String> onTrade;

  @override
  Widget build(BuildContext context) {
    final shown = options.trades.take(8).toList();
    return DjCard(
      padding: const EdgeInsets.all(14),
      border: error ? DJ.red : null,
      borderWidth: error ? 1.5 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tap(
            onTap: onSearch,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: DJ.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: DJ.line, width: 1.5),
              ),
              child: Row(
                children: [
                  Icon(Symbols.search_rounded, size: 21, color: DJ.mute),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search your work: plumber, welder…',
                      style: dj(15, color: DJ.faint),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 150).floor().clamp(2, 4);
              final w = (box.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in shown)
                    SizedBox(
                      width: w,
                      height: 96,
                      child: _TradeTile(
                        trade: t,
                        compact: true,
                        onTap: () => onTrade(t.code),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: onSearch,
              icon: const Icon(Symbols.apps_rounded, size: 18),
              label: Text(
                'See all ${options.trades.length} services',
                style: dj(14, weight: 750, color: DJ.teal),
              ),
            ),
          ),
          if (error)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Choose at least one service and its skills',
                textAlign: TextAlign.center,
                style: dj(12.5, color: DJ.red, weight: 650),
              ),
            ),
        ],
      ),
    );
  }
}

/// A chosen trade: icon with a count badge, its skills, edit / remove / make main.
class _TradeCard extends StatelessWidget {
  const _TradeCard({
    required this.trade,
    required this.pick,
    required this.main,
    required this.nameOf,
    required this.pendingCodes,
    required this.onEdit,
    required this.onRemove,
    this.onMakeMain,
  });
  final TradeOption trade;
  final TradePick pick;
  final bool main;
  final String Function(String code) nameOf;
  final Set<String> pendingCodes;
  final VoidCallback onEdit, onRemove;
  final VoidCallback? onMakeMain;

  @override
  Widget build(BuildContext context) {
    final names = [
      for (final c in pick.skills) (nameOf(c), pendingCodes.contains(c)),
      for (final n in pick.newSkills) (n, true),
    ];
    final waiting = names.where((n) => n.$2).length;
    const shownMax = 6;
    return Semantics(
      button: true,
      label:
          '${trade.name}, ${pick.count} skills${main ? ', main service' : ''}',
      child: Tap(
        onTap: onEdit,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          decoration: BoxDecoration(
            color: DJ.white,
            borderRadius: BorderRadius.circular(DJ.rCard),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                trade.color.withValues(alpha: DJ.isDark ? .22 : .12),
                DJ.white,
              ],
              stops: const [0, .6],
            ),
            border: Border.all(
              color: trade.color.withValues(alpha: main ? .6 : .25),
              width: main ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: trade.color.withValues(alpha: .12),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _Bounce(
                    trigger: pick.count,
                    child: IconTile(
                      trade.icon,
                      size: 46,
                      radius: 14,
                      fill: true,
                      bg: trade.color,
                      fg: DJ.white,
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
                                trade.name,
                                style: dj(15.5, weight: 800),
                              ),
                            ),
                            if (main) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Symbols.star_rounded,
                                size: 16,
                                fill: 1,
                                color: DJ.gold,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (main) 'Main service',
                            pick.count == 1
                                ? '1 skill'
                                : '${pick.count} skills',
                            if (waiting > 0) '$waiting waiting for approval',
                          ].join(' · '),
                          style: dj(12.5, color: DJ.mute, weight: 650),
                        ),
                      ],
                    ),
                  ),
                  Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (name, w) in names.take(shownMax))
                    _MiniChip(
                      name,
                      waiting: w,
                      tint: trade.color,
                      ink: trade.ink,
                    ),
                  if (names.length > shownMax)
                    _MiniChip('+${names.length - shownMax} more', muted: true),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: Icon(
                      Symbols.edit_rounded,
                      size: 16,
                      color: trade.ink,
                    ),
                    label: Text(
                      'Edit skills',
                      style: dj(13, weight: 750, color: trade.ink),
                    ),
                  ),
                  if (onMakeMain != null)
                    TextButton(
                      onPressed: onMakeMain,
                      child: Text(
                        'Make main',
                        style: dj(13, weight: 700, color: DJ.mute),
                      ),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: onRemove,
                    child: Text(
                      'Remove',
                      style: dj(13, weight: 650, color: DJ.mute),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A little pop whenever [trigger] changes (e.g. a skill was added).
class _Bounce extends StatelessWidget {
  const _Bounce({required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(trigger),
    tween: Tween(begin: calm(context) ? 1 : .82, end: 1),
    duration: const Duration(milliseconds: 420),
    curve: Curves.elasticOut,
    builder: (_, v, c) => Transform.scale(scale: v, child: c),
    child: child,
  );
}

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Duration(milliseconds: calm(context) ? 0 : 280),
    transitionBuilder: (child, a) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: child,
    ),
    child: count == 0
        ? const SizedBox(key: ValueKey(0), width: 22, height: 22)
        : Container(
            key: ValueKey(count),
            constraints: const BoxConstraints(minWidth: 22),
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DJ.gold,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: DJ.white, width: 2),
            ),
            child: Text(
              '$count',
              style: dj(11.5, weight: 900, color: DJ.brandNavy),
            ),
          ),
  );
}

class _MiniChip extends StatelessWidget {
  const _MiniChip(
    this.label, {
    this.waiting = false,
    this.muted = false,
    this.tint,
    this.ink,
  });
  final String label;
  final bool waiting, muted;
  final Color? tint, ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: waiting || muted
          ? DJ.sand
          : (tint ?? DJ.teal).withValues(alpha: DJ.isDark ? .26 : .14),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (waiting) ...[
          Icon(Symbols.schedule_rounded, size: 13, color: DJ.mute),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: dj(
              12.5,
              weight: 700,
              color: waiting || muted ? DJ.mute : (ink ?? DJ.teal),
            ),
          ),
        ),
      ],
    ),
  );
}

class _AddTradeButton extends StatelessWidget {
  const _AddTradeButton({
    required this.count,
    required this.full,
    required this.onTap,
  });
  final int count;
  final bool full;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: full ? .55 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: DJ.tealSoft.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(DJ.rCard),
          border: Border.all(color: DJ.teal.withValues(alpha: .35), width: 1.5),
        ),
        child: Row(
          children: [
            Icon(
              full ? Symbols.check_circle_rounded : Symbols.add_circle_rounded,
              color: DJ.teal,
              fill: 1,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                full
                    ? 'You have the most services (5). Remove one to add another.'
                    : 'Add another service',
                style: dj(14.5, weight: 750, color: DJ.teal),
              ),
            ),
            Text(
              '$count of ${TradePick.maxTrades}',
              style: dj(12.5, weight: 700, color: DJ.mute),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A trade as a button: icon, name and a couple of example skills.
class _TradeTile extends StatelessWidget {
  const _TradeTile({
    required this.trade,
    required this.onTap,
    this.count = 0,
    this.compact = false,
    this.disabled = false,
  });
  final TradeOption trade;
  final VoidCallback? onTap;
  final int count;
  final bool compact, disabled;

  @override
  Widget build(BuildContext context) {
    final chosen = count > 0;
    final examples = trade.skills.take(2).map((s) => s.name).join(' · ');
    return Semantics(
      button: true,
      selected: chosen,
      label: trade.name,
      child: Tap(
        onTap: disabled ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: double.infinity,
          padding: EdgeInsets.all(compact ? 10 : 12),
          decoration: BoxDecoration(
            color: chosen ? trade.tint(.12) : DJ.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: chosen ? trade.color : DJ.line,
              width: chosen ? 1.8 : 1,
            ),
            boxShadow: chosen
                ? [
                    BoxShadow(
                      color: trade.color.withValues(alpha: .22),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Opacity(
            opacity: disabled ? .45 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                      trade.icon,
                      size: compact ? 36 : 40,
                      radius: 12,
                      fill: true,
                      bg: chosen ? trade.color : trade.tint(.14),
                      fg: chosen ? DJ.white : trade.ink,
                    ),
                    const Spacer(),
                    AnimatedScale(
                      scale: chosen ? 1 : 0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutBack,
                      child: Icon(
                        Symbols.check_circle_rounded,
                        size: 22,
                        fill: 1,
                        color: trade.color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Fills what's left of the fixed-height tile; long names or big text shrink, never overflow.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: compact ? 140 : 150,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            trade.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: dj(
                              compact ? 13 : 14,
                              weight: 800,
                              height: 1.2,
                            ),
                          ),
                          if (!compact && examples.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              examples,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: dj(11.5, color: DJ.mute, height: 1.3),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// All the trades, searchable by trade and by skill. Pops (trade, skill to preselect).
class TradeChooserScreen extends StatefulWidget {
  const TradeChooserScreen({
    super.key,
    required this.options,
    required this.picks,
  });
  final ArtisanRegistrationOptions options;
  final List<TradePick> picks;

  @override
  State<TradeChooserScreen> createState() => _TradeChooserScreenState();
}

class _TradeChooserScreenState extends State<TradeChooserScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _countOf(String code) =>
      widget.picks.where((p) => p.trade == code).firstOrNull?.count ?? 0;

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final full = widget.picks.length >= TradePick.maxTrades;
    final trades = widget.options.trades.where((t) {
      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q) ||
          t.code.contains(q) ||
          t.skills.any((s) => s.matches(q));
    }).toList();
    final skillHits = q.length < 2
        ? const <(TradeOption, TradeSkill)>[]
        : [
            for (final t in widget.options.trades)
              for (final s in t.skills)
                if (s.matches(q)) (t, s),
          ].take(8).toList();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                TopBar(
                  title: 'Choose a service',
                  sub: full
                      ? 'You have 5 services'
                      : '${widget.picks.length} of ${TradePick.maxTrades} chosen',
                  onBack: () => Navigator.pop(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: DjInput(
                    controller: _search,
                    hint: 'Search a service or skill',
                    prefixIcon: Symbols.search_rounded,
                    textInputAction: TextInputAction.search,
                    suffix: _q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Symbols.close_rounded),
                            onPressed: () => setState(() {
                              _search.clear();
                              _q = '';
                            }),
                          ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                    children: [
                      if (full)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'You can edit your services below. To add a new one, remove one first.',
                            style: dj(13, color: DJ.goldInk, weight: 650),
                          ),
                        ),
                      if (trades.isEmpty && skillHits.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 30),
                          child: Column(
                            children: [
                              Icon(
                                Symbols.search_off_rounded,
                                size: 40,
                                color: DJ.faint,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Nothing matches “${_q.trim()}”',
                                textAlign: TextAlign.center,
                                style: dj(15, weight: 750),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Try another word, or pick the closest service and type your work under “Other skill”.',
                                textAlign: TextAlign.center,
                                style: dj(13, color: DJ.mute, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      LayoutBuilder(
                        builder: (context, box) {
                          final cols = (box.maxWidth / 165).floor().clamp(2, 4);
                          final w = (box.maxWidth - (cols - 1) * 10) / cols;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final t in trades)
                                SizedBox(
                                  width: w,
                                  height: 128,
                                  child: _TradeTile(
                                    trade: t,
                                    count: _countOf(t.code),
                                    disabled: full && _countOf(t.code) == 0,
                                    onTap: () =>
                                        Navigator.pop(context, (t.code, null)),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      if (skillHits.isNotEmpty) ...[
                        SectionLabel('Skills that match'),
                        DjCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final (i, (t, s)) in skillHits.indexed) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    color: DJ.line,
                                    indent: 60,
                                  ),
                                ListTile(
                                  enabled: !(full && _countOf(t.code) == 0),
                                  leading: IconTile(
                                    t.icon,
                                    size: 36,
                                    radius: 10,
                                  ),
                                  title: Text(
                                    s.name,
                                    style: dj(14.5, weight: 700),
                                  ),
                                  subtitle: Text(
                                    t.name,
                                    style: dj(12.5, color: DJ.mute),
                                  ),
                                  trailing: Icon(
                                    Symbols.add_circle_rounded,
                                    color: DJ.teal,
                                  ),
                                  onTap: () =>
                                      Navigator.pop(context, (t.code, s.code)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The skills of one trade: popular ones as big buttons, the rest in a list, a search,
/// and "Other skill" for work not in the list (with "Did you mean" from the server).
class TradeSkillsScreen extends StatefulWidget {
  const TradeSkillsScreen({
    super.key,
    required this.trade,
    required this.pick,
    required this.isNew,
    this.isMain = false,
    this.skillNames = const {},
    this.pendingCodes = const {},
  });
  final TradeOption trade;
  final TradePick pick;
  final bool isNew, isMain;
  final Map<String, String> skillNames;
  final Set<String> pendingCodes;

  @override
  State<TradeSkillsScreen> createState() => _TradeSkillsScreenState();
}

class _TradeSkillsScreenState extends State<TradeSkillsScreen> {
  late final TradePick _pick = widget.pick.copy();
  final _search = TextEditingController();
  final _other = TextEditingController();
  final _otherFocus = FocusNode();
  final _otherKey = GlobalKey();
  String _q = '';
  Timer? _debounce;
  List<TradeSkill> _suggest = const [];
  bool _suggesting = false;
  String? _otherError;

  TradeOption get _t => widget.trade;

  bool get _changed =>
      _pick.skills.join(',') != widget.pick.skills.join(',') ||
      _pick.newSkills.join(',') != widget.pick.newSkills.join(',');

  /// Back with changes: keep them or drop them, never lose them silently.
  Future<void> _leave() async {
    if (!_changed) {
      Navigator.pop(context);
      return;
    }
    final keep = await showDjSheet<bool>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Keep your changes?',
            textAlign: TextAlign.center,
            style: djDisplay(20, weight: 800),
          ),
          const SizedBox(height: 6),
          Text(
            _pick.count == 0
                ? 'You haven’t picked any skill for ${_t.name} yet.'
                : 'You picked ${_pick.count} skill${_pick.count == 1 ? '' : 's'} for ${_t.name}.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 18),
          if (_pick.count > 0) ...[
            DjButton(
              'Keep them',
              icon: Symbols.check_rounded,
              onPressed: () => Navigator.pop(sheet, true),
            ),
            const SizedBox(height: 8),
          ],
          DjButton(
            widget.isNew ? 'Don’t add ${_t.name}' : 'Discard changes',
            variant: BtnVariant.secondary,
            onPressed: () => Navigator.pop(sheet, false),
          ),
        ],
      ),
    );
    if (!mounted || keep == null) return;
    Navigator.pop(context, keep && _pick.count > 0 ? _EditResult(_pick) : null);
  }

  @override
  void initState() {
    super.initState();
    _otherFocus.addListener(_onOtherFocus);
  }

  void _onOtherFocus() {
    if (!mounted) return;
    setState(() {});
    // Wait for the keyboard to open, then bring the box (and its suggestions) into view.
    if (_otherFocus.hasFocus) _showOther(const Duration(milliseconds: 380));
  }

  /// Keeps the "Other skill" box and its suggestions above the keyboard.
  void _showOther([Duration after = const Duration(milliseconds: 240)]) {
    Future.delayed(after, () {
      final c = _otherKey.currentContext;
      if (!mounted || c == null || !c.mounted) return;
      Scrollable.ensureVisible(
        c,
        alignment: 1,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _otherFocus.removeListener(_onOtherFocus);
    _search.dispose();
    _other.dispose();
    _otherFocus.dispose();
    super.dispose();
  }

  Future<void> _confirmRemove() async {
    final ok = await showDjSheet<bool>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(_t.icon, size: 56)),
          const SizedBox(height: 12),
          Text(
            'Remove ${_t.name}?',
            textAlign: TextAlign.center,
            style: djDisplay(20, weight: 800),
          ),
          const SizedBox(height: 6),
          Text(
            'You can add it again later.',
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 18),
          DjButton(
            'Yes, remove it',
            variant: BtnVariant.secondary,
            onPressed: () => Navigator.pop(sheet, true),
          ),
          const SizedBox(height: 8),
          DjButton('Keep it', onPressed: () => Navigator.pop(sheet, false)),
        ],
      ),
    );
    if (ok == true && mounted)
      Navigator.pop(context, const _EditResult.remove());
  }

  void _toggle(String code) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _pick.skills.contains(code)
          ? _pick.skills.remove(code)
          : _pick.skills.add(code);
    });
  }

  void _onOther(String text) {
    _debounce?.cancel();
    final q = text.trim();
    setState(() {
      _otherError = null;
      if (q.length < 2) {
        _suggest = const [];
        _suggesting = false;
      }
    });
    if (q.length < 2) return;
    // Instant matches from this trade's list while the server answers.
    final local = _t.skills
        .where((s) => s.matches(q) && !_pick.skills.contains(s.code))
        .take(3)
        .toList();
    setState(() {
      _suggest = local;
      _suggesting = true;
    });
    _showOther();
    _debounce = Timer(const Duration(milliseconds: 380), () async {
      List<TradeSkill> found = local;
      try {
        final r = await context.read<DjobsApi>().skillMatches(
          q,
          category: _t.code,
        );
        final rows = r['data'] is List ? r['data'] as List : const [];
        final server = <TradeSkill>[
          for (final row in rows)
            if (row is Map && row['code'] is String)
              _t.skill(row['code'] as String) ??
                  TradeSkill(
                    code: row['code'] as String,
                    name: '${row['name'] ?? row['code']}',
                  ),
        ].where((s) => !_pick.skills.contains(s.code)).toList();
        if (server.isNotEmpty) found = server.take(3).toList();
      } on ApiException {
        // Offline or an older server: the list on the phone is enough.
      }
      if (!mounted || _other.text.trim() != q) return;
      setState(() {
        _suggest = found;
        _suggesting = false;
      });
      _showOther();
    });
  }

  void _useSuggestion(TradeSkill s) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      if (!_pick.skills.contains(s.code)) _pick.skills.add(s.code);
      _other.clear();
      _suggest = const [];
      _otherError = null;
    });
  }

  void _addOther() {
    final name = _other.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    String? err;
    final inList = _t.skills
        .where((s) => s.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (name.length < 2) {
      err = 'Type at least 2 letters';
    } else if (name.length > 60) {
      err = 'Keep it under 60 letters';
    } else if (inList != null) {
      _useSuggestion(inList);
      return;
    } else if (_pick.newSkills.any(
      (n) => n.toLowerCase() == name.toLowerCase(),
    )) {
      err = 'You already added that';
    } else if (_pick.newSkills.length >= TradePick.maxNewSkills) {
      err = 'You can add up to ${TradePick.maxNewSkills} of your own';
    }
    if (err != null) {
      setState(() => _otherError = err);
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _pick.newSkills.add(name);
      _other.clear();
      _suggest = const [];
      _otherError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final popular = _t.skills.where((s) => s.popular).toList();
    final rest = _t.skills.where((s) => !s.popular).toList();
    final hits = q.isEmpty
        ? const <TradeSkill>[]
        : _t.skills.where((s) => s.matches(q)).toList();
    final kept = [
      for (final c in _pick.skills)
        if (_t.skill(c) == null) c,
    ];
    final count = _pick.count;
    final full = _pick.newSkills.length >= TradePick.maxNewSkills;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  TopBar(
                    title: _t.name,
                    sub: count == 0
                        ? 'Tap the skills you do'
                        : count == 1
                        ? '1 skill chosen'
                        : '$count skills chosen',
                    onBack: _leave,
                  ),
                  Expanded(
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: [
                        Reveal(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  _t.color,
                                  Color.lerp(
                                    _t.color,
                                    const Color(0xFF0B1B24),
                                    .35,
                                  )!,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: _t.color.withValues(alpha: .3),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                _Bounce(
                                  trigger: count,
                                  child: Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: .18,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Icon(
                                      _t.icon,
                                      color: Colors.white,
                                      size: 30,
                                      fill: 1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Tap each skill you do',
                                        style: dj(
                                          16,
                                          weight: 800,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Customers nearby who need it can find you. Change it any time.',
                                        style: dj(
                                          12.5,
                                          color: Colors.white.withValues(
                                            alpha: .85,
                                          ),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    end: _t.skills.isEmpty
                                        ? 0
                                        : (count / _t.skills.length)
                                              .clamp(0, 1)
                                              .toDouble(),
                                  ),
                                  duration: Duration(
                                    milliseconds: calm(context) ? 0 : 420,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, _) => SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CircularProgressIndicator(
                                          value: v,
                                          strokeWidth: 4,
                                          color: Colors.white,
                                          backgroundColor: Colors.white
                                              .withValues(alpha: .25),
                                        ),
                                        Text(
                                          '$count',
                                          style: dj(
                                            16,
                                            weight: 900,
                                            color: Colors.white,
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
                        const SizedBox(height: 12),
                        if (_t.skills.length > 6)
                          DjInput(
                            controller: _search,
                            hint: 'Search ${_t.name.toLowerCase()} skills',
                            prefixIcon: Symbols.search_rounded,
                            suffix: _q.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear',
                                    icon: const Icon(Symbols.close_rounded),
                                    onPressed: () => setState(() {
                                      _search.clear();
                                      _q = '';
                                    }),
                                  ),
                            onChanged: (v) => setState(() => _q = v),
                          ),
                        if (q.isNotEmpty) ...[
                          SectionLabel(
                            hits.isEmpty ? 'No match' : 'Matching skills',
                            top: 18,
                          ),
                          if (hits.isEmpty)
                            DjCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'No ${_t.name.toLowerCase()} skill matches “${_q.trim()}”.',
                                    style: dj(14, weight: 700),
                                  ),
                                  const SizedBox(height: 8),
                                  DjButton(
                                    'Add “${_q.trim()}” as my own skill',
                                    variant: BtnVariant.secondary,
                                    icon: Symbols.add_rounded,
                                    onPressed: full
                                        ? null
                                        : () {
                                            _other.text = _q.trim();
                                            setState(() {
                                              _search.clear();
                                              _q = '';
                                            });
                                            _addOther();
                                          },
                                  ),
                                ],
                              ),
                            )
                          else
                            _SkillList(
                              skills: hits,
                              selected: _pick.skills,
                              onToggle: _toggle,
                              color: _t.color,
                              ink: _t.ink,
                            ),
                        ] else ...[
                          if (popular.isNotEmpty) ...[
                            SectionLabel('Popular', top: 18),
                            _SkillList(
                              skills: popular,
                              selected: _pick.skills,
                              onToggle: _toggle,
                              color: _t.color,
                              ink: _t.ink,
                            ),
                          ],
                          if (rest.isNotEmpty) ...[
                            SectionLabel(
                              popular.isEmpty ? 'Skills' : 'More skills',
                            ),
                            _SkillList(
                              skills: rest,
                              selected: _pick.skills,
                              onToggle: _toggle,
                              color: _t.color,
                              ink: _t.ink,
                            ),
                          ],
                          if (_t.skills.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Text(
                                'This service has no list yet. Type the work you do below.',
                                style: dj(13.5, color: DJ.mute),
                              ),
                            ),
                        ],
                        if (kept.isNotEmpty) ...[
                          SectionLabel('Waiting for approval'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final c in kept)
                                _RemovableChip(
                                  widget.skillNames[c] ?? c,
                                  waiting:
                                      widget.pendingCodes.contains(c) ||
                                      widget.skillNames.containsKey(c),
                                  onRemove: () =>
                                      setState(() => _pick.skills.remove(c)),
                                ),
                            ],
                          ),
                        ],
                        SectionLabel(
                          'Other skill',
                          trailing: Text(
                            '${_pick.newSkills.length} of ${TradePick.maxNewSkills}',
                            style: dj(12.5, color: DJ.mute, weight: 650),
                          ),
                        ),
                        Text(
                          'Not in the list? Type it in your own words. It waits for approval by your partner manager.',
                          style: dj(12.5, color: DJ.mute, height: 1.4),
                        ),
                        const SizedBox(height: 10),
                        Column(
                          key: _otherKey,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: DjInput(
                                    controller: _other,
                                    focusNode: _otherFocus,
                                    hint: full
                                        ? 'You added 3 of your own'
                                        : 'e.g. Borehole pump repair',
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    textInputAction: TextInputAction.done,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(60),
                                    ],
                                    error: _otherError,
                                    onChanged: full ? null : _onOther,
                                    onSubmitted: (_) => _addOther(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconBtn(
                                  Symbols.add_rounded,
                                  bg: DJ.navy,
                                  color: DJ.paper,
                                  size: 50,
                                  onTap: full ? null : _addOther,
                                ),
                              ],
                            ),
                            AnimatedSize(
                              duration: Duration(
                                milliseconds: calm(context) ? 0 : 220,
                              ),
                              alignment: Alignment.topCenter,
                              child: _suggest.isEmpty && !_suggesting
                                  ? const SizedBox(width: double.infinity)
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                'Did you mean?',
                                                style: dj(13, weight: 750),
                                              ),
                                              if (_suggesting) ...[
                                                const SizedBox(width: 8),
                                                Spinner(size: 12),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              for (final s in _suggest)
                                                ActionChip(
                                                  avatar: Icon(
                                                    Symbols.add_rounded,
                                                    size: 16,
                                                    color: DJ.teal,
                                                  ),
                                                  label: Text(
                                                    s.name,
                                                    style: dj(
                                                      13,
                                                      weight: 700,
                                                      color: DJ.teal,
                                                    ),
                                                  ),
                                                  backgroundColor: DJ.tealSoft,
                                                  side: BorderSide.none,
                                                  onPressed: () =>
                                                      _useSuggestion(s),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        if (_pick.newSkills.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          // (typed skills)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final n in _pick.newSkills)
                                _RemovableChip(
                                  n,
                                  waiting: true,
                                  onRemove: () =>
                                      setState(() => _pick.newSkills.remove(n)),
                                ),
                            ],
                          ),
                        ],
                        if (!widget.isNew) ...[
                          const SizedBox(height: 28),
                          Center(
                            child: TextButton.icon(
                              onPressed: _confirmRemove,
                              icon: Icon(
                                Symbols.delete_rounded,
                                size: 18,
                                color: DJ.mute,
                              ),
                              label: Text(
                                'Remove ${_t.name} from my services',
                                style: dj(13.5, weight: 650, color: DJ.mute),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!(_otherFocus.hasFocus &&
                      MediaQuery.viewInsetsOf(context).bottom > 0))
                    FooterBar(
                      child: Row(
                        children: [
                          Expanded(
                            child: DjButton(
                              count == 0
                                  ? 'Pick at least one skill'
                                  : count == 1
                                  ? 'Done · 1 skill'
                                  : 'Done · $count skills',
                              icon: count == 0 ? null : Symbols.check_rounded,
                              onPressed: count == 0
                                  ? null
                                  : () => Navigator.pop(
                                      context,
                                      _EditResult(_pick),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkillList extends StatelessWidget {
  const _SkillList({
    required this.skills,
    required this.selected,
    required this.onToggle,
    this.color,
    this.ink,
  });
  final List<TradeSkill> skills;
  final List<String> selected;
  final ValueChanged<String> onToggle;
  final Color? color, ink;

  @override
  Widget build(BuildContext context) => DjCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, s) in skills.indexed) ...[
          if (i > 0) Divider(height: 1, color: DJ.line, indent: 16),
          Reveal(
            index: i < 10 ? i : 10,
            from: const Offset(0, 12),
            child: _SkillRow(
              skill: s,
              on: selected.contains(s.code),
              onTap: () => onToggle(s.code),
              color: color ?? DJ.teal,
              ink: ink ?? DJ.teal,
            ),
          ),
        ],
      ],
    ),
  );
}

class _SkillRow extends StatelessWidget {
  const _SkillRow({
    required this.skill,
    required this.on,
    required this.onTap,
    required this.color,
    required this.ink,
  });
  final TradeSkill skill;
  final bool on;
  final VoidCallback onTap;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: skill.name,
    child: InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        color: on
            ? color.withValues(alpha: DJ.isDark ? .24 : .12)
            : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    skill.name,
                    style: dj(
                      14.5,
                      weight: on ? 800 : 650,
                      color: on ? ink : DJ.navy,
                    ),
                  ),
                  if (skill.description != null &&
                      skill.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      skill.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: dj(12.5, color: DJ.mute, height: 1.35),
                    ),
                  ],
                  if (skill.licensed) ...[
                    const SizedBox(height: 5),
                    Pill('LICENCE NEEDED', tone: PillTone.neutral),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? color : Colors.transparent,
                border: Border.all(color: on ? color : DJ.line, width: 2),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: .35),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                scale: on ? 1 : 0,
                child: Icon(Symbols.check_rounded, size: 17, color: DJ.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip(
    this.label, {
    required this.onRemove,
    this.waiting = false,
  });
  final String label;
  final bool waiting;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
    decoration: BoxDecoration(
      color: waiting ? DJ.sand : DJ.tealSoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (waiting) ...[
          Icon(Symbols.schedule_rounded, size: 14, color: DJ.mute),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: dj(13, weight: 750, color: waiting ? DJ.navy : DJ.teal),
              ),
              if (waiting)
                Text(
                  'Waiting for approval',
                  style: dj(10.5, weight: 650, color: DJ.mute),
                ),
            ],
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Remove $label',
          onPressed: onRemove,
          icon: Icon(Symbols.close_rounded, size: 16, color: DJ.mute),
        ),
      ],
    ),
  );
}
