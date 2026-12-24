import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;

/// A complaint not about a job (POST /cases).
const generalCaseTypes = [
  ('app', 'Problem with the app', Symbols.phone_android_rounded),
  ('account', 'Account or sign-in', Symbols.account_circle_rounded),
  ('payment', 'Payment or payout', Symbols.payments_rounded),
  ('safety', 'Safety or behaviour', Symbols.health_and_safety_rounded),
  ('quality', 'Quality of the service', Symbols.star_half_rounded),
  ('other', 'Something else', Symbols.help_rounded),
];

Json _unwrap(Json r) =>
    r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : r;

String _s(Object? v) => v is String ? v : (v == null ? '' : '$v');

String _when(Object? iso) {
  final at = DateTime.tryParse(_s(iso))?.toLocal();
  if (at == null) return '';
  final now = DateTime.now();
  if (now.difference(at).inDays == 0 && now.day == at.day) {
    return DateFormat('h:mm a').format(at);
  }
  return DateFormat('d MMM, h:mm a').format(at);
}

(String, PillTone) _status(String status) => switch (status) {
  'resolved' || 'closed' => ('RESOLVED', PillTone.teal),
  'escalated' => ('ESCALATED', PillTone.gold),
  'pending_finance' => ('WITH FINANCE', PillTone.gold),
  _ => ('OPEN', PillTone.navy),
};

/// "Report a problem": the user's complaints and job problems, newest first.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.artisan});
  final bool artisan;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Json>? _cases;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<DjobsApi>().listMyCases();
      final rows = r['data'] is List ? r['data'] as List : const [];
      if (!mounted) return;
      setState(() {
        _cases = [
          for (final c in rows)
            if (c is Map) Map<String, dynamic>.from(c),
        ];
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detailForUi);
    }
  }

  Future<void> _new() async {
    final created = await djPush<Json>(
      context,
      NewReportScreen(artisan: widget.artisan),
    );
    if (created == null || !mounted) return;
    unawaited(_load());
    final id = _s(created['id']);
    if (id.isNotEmpty) {
      await djPush(context, CaseThreadScreen(id: id, first: created));
      if (mounted) unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cases = _cases;
    final open = cases?.where((c) => _s(c['status']) != 'resolved').length ?? 0;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                TopBar(
                  title: 'Report a problem',
                  sub: cases == null || cases.isEmpty
                      ? 'We reply here and by SMS'
                      : '$open open · ${cases.length} in all',
                  onBack: () => Navigator.pop(context),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: DJ.teal,
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        Reveal(
                          child: DjCard(
                            onTap: _new,
                            color: DJ.brandNavy,
                            border: Colors.transparent,
                            child: Row(
                              children: [
                                IconTile(
                                  Symbols.flag_rounded,
                                  size: 46,
                                  bg: DJ.gold,
                                  fg: DJ.brandNavy,
                                  fill: true,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Tell us what went wrong',
                                        style: dj(16, weight: 800, color: Colors.white),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'The app, your account, money, safety or anything else. For a job, open the job and tap “Report a problem”.',
                                        style: dj(12.5, color: Colors.white70, height: 1.35),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Symbols.chevron_right_rounded, color: Colors.white),
                              ],
                            ),
                          ),
                        ),
                        if (_error != null && cases == null) ...[
                          const SizedBox(height: 16),
                          ErrorBanner(_error!),
                          DjButton(
                            'Try again',
                            variant: BtnVariant.secondary,
                            icon: Symbols.refresh_rounded,
                            onPressed: _load,
                          ),
                        ] else if (cases == null)
                          Padding(
                            padding: const EdgeInsets.all(40),
                            child: Center(child: Spinner()),
                          )
                        else if (cases.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Column(
                              children: [
                                Icon(Symbols.inbox_rounded, size: 44, color: DJ.faint),
                                const SizedBox(height: 10),
                                Text('No reports yet', style: dj(15, weight: 750)),
                                const SizedBox(height: 4),
                                Text(
                                  'When you report something, you can follow it here.',
                                  textAlign: TextAlign.center,
                                  style: dj(13, color: DJ.mute),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          SectionLabel('Your reports'),
                          for (final (i, c) in cases.indexed)
                            Reveal(
                              index: i + 1,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _CaseRow(
                                  c: c,
                                  onTap: () async {
                                    await djPush(
                                      context,
                                      CaseThreadScreen(id: _s(c['id']), first: c),
                                    );
                                    if (mounted) unawaited(_load());
                                  },
                                ),
                              ),
                            ),
                        ],
                      ],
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

class _CaseRow extends StatelessWidget {
  const _CaseRow({required this.c, required this.onTap});
  final Json c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = _status(_s(c['status']));
    final job = c['job'] is Map ? c['job'] as Map : null;
    final type = _s(c['type']);
    final icon = generalCaseTypes.where((t) => t.$1 == type).firstOrNull?.$3 ??
        Symbols.report_rounded;
    return DjCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconTile(icon, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _s(c['type_label']).isEmpty ? 'Problem' : _s(c['type_label']),
                        style: dj(14.5, weight: 750),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Pill(label, tone: tone),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    _s(c['ref']),
                    if (job != null) _s(job['ref']).isEmpty ? _s(job['title']) : _s(job['ref']),
                    _when(c['updated_at'] ?? c['created_at']),
                  ].where((x) => x.isNotEmpty).join(' · '),
                  style: dj(12.5, color: DJ.mute),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    );
  }
}

/// Pick what it's about, describe it, send. Pops the new case.
class NewReportScreen extends StatefulWidget {
  const NewReportScreen({super.key, required this.artisan});
  final bool artisan;

  @override
  State<NewReportScreen> createState() => _NewReportScreenState();
}

class _NewReportScreenState extends State<NewReportScreen> {
  String? _type;
  final _text = TextEditingController();
  bool _busy = false, _tried = false;
  String? _error;

  static const _min = 10, _max = 2000;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  int get _len => _text.text.trim().length;
  bool get _ok => _type != null && _len >= _min && _len <= _max;

  Future<void> _send() async {
    if (!_ok) {
      setState(() => _tried = true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await context.read<DjobsApi>().openGeneralCase(
        _type!,
        _text.text.trim(),
        as: widget.artisan ? 'artisan' : 'customer',
      );
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      Navigator.pop(context, _unwrap(r));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.status == 409
            ? 'You already have 3 reports open. We’ll reply to those first; you can add to them below.'
            : e.fields['description']?.firstOrNull ??
                  e.fields['type']?.firstOrNull ??
                  e.detailForUi,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  TopBar(
                    title: 'New report',
                    onBack: _busy ? null : () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: ListView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        Text('What is it about?', style: dj(15, weight: 750)),
                        const SizedBox(height: 10),
                        LayoutBuilder(
                          builder: (context, box) {
                            final cols = box.maxWidth > 460 ? 3 : 2;
                            final w = (box.maxWidth - (cols - 1) * 10) / cols;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final t in generalCaseTypes)
                                  SizedBox(
                                    width: w,
                                    child: _TypeTile(
                                      label: t.$2,
                                      icon: t.$3,
                                      on: _type == t.$1,
                                      onTap: _busy
                                          ? null
                                          : () {
                                              HapticFeedback.selectionClick();
                                              setState(() => _type = t.$1);
                                            },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        if (_tried && _type == null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Choose what it’s about',
                              style: dj(12.5, color: DJ.red, weight: 650),
                            ),
                          ),
                        const SizedBox(height: 20),
                        Text('Tell us what happened', style: dj(15, weight: 750)),
                        const SizedBox(height: 10),
                        DjInput(
                          controller: _text,
                          hint: 'e.g. The app closes when I open my receipts.',
                          maxLines: 7,
                          minLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          inputFormatters: [LengthLimitingTextInputFormatter(_max)],
                          error: _tried && _len < _min
                              ? 'Write at least $_min letters'
                              : null,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '$_len / $_max',
                            style: dj(12, color: _len > _max ? DJ.red : DJ.mute),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No money is held for this kind of report. For a problem with a job, open the job instead so we can hold the payment if needed.',
                          style: dj(12.5, color: DJ.mute, height: 1.4),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          ErrorBanner(_error!),
                        ],
                      ],
                    ),
                  ),
                  FooterBar(
                    child: DjButton(
                      'Send report',
                      icon: Symbols.send_rounded,
                      loading: _busy,
                      onPressed: _busy ? null : _send,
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

class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.label,
    required this.icon,
    required this.on,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: label,
    child: Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 92),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? DJ.tealSoft : DJ.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? DJ.teal : DJ.line, width: on ? 1.6 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: DJ.teal, fill: on ? 1 : 0),
                const Spacer(),
                if (on) Icon(Symbols.check_circle_rounded, color: DJ.teal, fill: 1, size: 20),
              ],
            ),
            const SizedBox(height: 8),
            Text(label, style: dj(13.5, weight: 750, height: 1.25)),
          ],
        ),
      ),
    ),
  );
}

/// One case with its messages, and a reply box while it's open.
class CaseThreadScreen extends StatefulWidget {
  const CaseThreadScreen({super.key, required this.id, this.first});
  final String id;
  final Json? first;

  @override
  State<CaseThreadScreen> createState() => _CaseThreadScreenState();
}

class _CaseThreadScreenState extends State<CaseThreadScreen> {
  late Json? _case = widget.first;
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false, _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final r = await context.read<DjobsApi>().getMyCase(widget.id);
      if (!mounted) return;
      setState(() {
        _case = _unwrap(r);
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.detailForUi;
        });
      }
    }
  }

  bool get _resolved => _s(_case?['status']) == 'resolved';

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty || _sending || _resolved) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().replyToCase(widget.id, body);
      _reply.clear();
      await _load();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 409) await _load();
      if (mounted) {
        setState(
          () => _error = e.status == 409
              ? 'This case is resolved, so it can’t take replies.'
              : e.fields['body']?.firstOrNull ?? e.detailForUi,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _case;
    final (label, tone) = _status(_s(c?['status']));
    final messages = [
      for (final m in (c?['messages'] is List ? c!['messages'] as List : const []))
        if (m is Map) Map<String, dynamic>.from(m),
    ];
    final job = c?['job'] is Map ? c!['job'] as Map : null;
    final resolution = _s(c?['resolution']);
    final outcome = _s(c?['outcome_label']);
    final hold = _s(c?['hold']);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                TopBar(
                  title: _s(c?['ref']).isEmpty ? 'Report' : _s(c?['ref']),
                  sub: _s(c?['type_label']),
                  onBack: () => Navigator.pop(context),
                  trailing: c == null ? null : Pill(label, tone: tone),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: DJ.teal,
                    onRefresh: _load,
                    child: ListView(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      children: [
                        if (job != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              'About job ${_s(job['ref'])}${_s(job['title']).isEmpty ? '' : ' · ${_s(job['title'])}'}',
                              style: dj(13, color: DJ.mute, weight: 650),
                            ),
                          ),
                        if (hold.isNotEmpty && !_resolved)
                          _Note(
                            icon: Symbols.lock_clock_rounded,
                            text: hold == 'payouts'
                                ? 'Payouts for this are on hold until it’s settled.'
                                : 'The job’s payment is on hold until it’s settled.',
                          ),
                        if (_resolved && (resolution.isNotEmpty || outcome.isNotEmpty))
                          _Note(
                            icon: Symbols.task_alt_rounded,
                            teal: true,
                            text: [outcome, resolution].where((x) => x.isNotEmpty).join(': '),
                          ),
                        if (_loading && messages.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(30),
                            child: Center(child: Spinner()),
                          ),
                        if (!_loading && messages.isEmpty && _s(c?['description']).isNotEmpty)
                          _Bubble(mine: true, who: 'You', body: _s(c?['description']), at: _when(c?['created_at'])),
                        for (final m in messages)
                          _Bubble(
                            mine: _s(m['from']) == 'you',
                            who: switch (_s(m['from'])) {
                              'you' => 'You',
                              'djobs' => 'D-JOBS',
                              'system' => 'D-JOBS',
                              'customer' => 'Customer',
                              'artisan' => 'Artisan',
                              final o => o,
                            },
                            body: _s(m['body']),
                            at: _when(m['created_at'] ?? m['at']),
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          ErrorBanner(_error!),
                        ],
                      ],
                    ),
                  ),
                ),
                if (c != null)
                  FooterBar(
                    child: _resolved
                        ? Text(
                            'This case is resolved. Open a new report if you need more help.',
                            textAlign: TextAlign.center,
                            style: dj(13, color: DJ.mute),
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: DjInput(
                                  controller: _reply,
                                  hint: 'Write a reply',
                                  maxLines: 4,
                                  minLines: 1,
                                  textCapitalization: TextCapitalization.sentences,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _sending
                                  ? SizedBox(width: 44, height: 44, child: Center(child: Spinner()))
                                  : IconBtn(
                                      Symbols.send_rounded,
                                      bg: DJ.navy,
                                      color: DJ.paper,
                                      size: 44,
                                      onTap: _reply.text.trim().isEmpty ? null : _send,
                                    ),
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

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.teal = false});
  final IconData icon;
  final String text;
  final bool teal;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: teal ? DJ.tealSoft : DJ.goldSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: teal ? DJ.teal : DJ.goldInk),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: dj(13, height: 1.4, weight: 650, color: teal ? DJ.teal : DJ.goldInk),
          ),
        ),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.mine, required this.who, required this.body, required this.at});
  final bool mine;
  final String who, body, at;

  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(
          color: mine ? DJ.navy : DJ.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          boxShadow: mine ? null : DJ.lift(),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [who, at].where((x) => x.isNotEmpty).join(' · '),
              style: dj(11, weight: 750, color: mine ? DJ.paper.withValues(alpha: .7) : DJ.mute),
            ),
            const SizedBox(height: 3),
            Text(body, style: dj(14, height: 1.4, color: mine ? DJ.paper : DJ.navy)),
          ],
        ),
      ),
    ),
  );
}
