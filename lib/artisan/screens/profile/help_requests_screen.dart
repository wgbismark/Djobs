import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/support/support.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

String _s(Object? v) => v == null ? '' : '$v'.trim();

String _when(Object? iso) {
  final t = DateTime.tryParse(_s(iso))?.toLocal();
  if (t == null) return '';
  final now = DateTime.now();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return today ? 'Today, ${DateFormat('h:mm a').format(t)}' : DateFormat('EEE d MMM, h:mm a').format(t);
}

/// "Ask your partner manager for help" (GET/POST /artisans/me/help-requests).
/// They have 48 hours to answer; the answer also comes by SMS.
class HelpRequestsScreen extends StatefulWidget {
  const HelpRequestsScreen({super.key, this.managerName = ''});
  final String managerName;

  @override
  State<HelpRequestsScreen> createState() => _HelpRequestsScreenState();
}

class _HelpRequestsScreenState extends State<HelpRequestsScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>>? _list;
  Map<String, dynamic>? _transfer;
  bool _loading = true, _sending = false, _tried = false;
  String? _loadError, _sendError;

  /// 409 "no active partner manager": the form is replaced by a way to D-JOBS support.
  bool _noManager = false;

  static const _min = 5, _max = 500;
  int get _len => _text.text.trim().length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Map<String, dynamic> _data(Map r) => r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : Map<String, dynamic>.from(r);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final d = _data(await context.read<DjobsApi>().listHelpRequests().timeout(const Duration(seconds: 25)));
      if (!mounted) return;
      setState(() {
        _list = [
          for (final x in (d['help_requests'] as List? ?? const []))
            if (x is Map) Map<String, dynamic>.from(x),
        ];
        _transfer = d['transfer'] is Map ? Map<String, dynamic>.from(d['transfer'] as Map) : null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.offline ? 'No connection. Check your data, then try again.' : (e.message.isEmpty ? 'Couldn’t load your questions.' : e.message);
      });
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'D-JOBS is taking too long to answer. Try again.';
        });
      }
    }
  }

  /// The last question still waits for an answer: no second one until then.
  Map<String, dynamic>? get _waiting => _list?.where((r) => r['status'] == 'open').firstOrNull;

  Future<void> _send() async {
    final msg = _text.text.trim();
    if (msg.length < _min || msg.length > _max) return setState(() => _tried = true);
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      final r = await context.read<DjobsApi>().askPartnerManager(msg).timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final d = _data(r);
      final req = d['help_request'] is Map ? Map<String, dynamic>.from(d['help_request'] as Map) : (d['id'] != null ? d : null);
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _text.clear();
        _tried = false;
        if (req != null) _list = [req, ...?_list];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Sent. Your partner manager has 48 hours to answer; you’ll also get an SMS.')),
      );
      unawaited(_load());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.status == 409 && _waiting == null && !RegExp('waiting|answer', caseSensitive: false).hasMatch(e.message)) _noManager = true;
        _sendError = e.offline
            ? 'No connection. Your message is kept: try again when you have data.'
            : e.fields['message']?.firstOrNull ?? (e.message.isEmpty ? 'Couldn’t send. Please try again.' : e.message);
      });
      if (e.status == 409) unawaited(_load());
    } on TimeoutException {
      if (mounted) setState(() => _sendError = 'D-JOBS is taking too long to answer. Your message is kept: try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _waiting;
    final who = widget.managerName.isEmpty ? 'your partner manager' : widget.managerName;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                TopBar(title: 'Ask for help', sub: widget.managerName.isEmpty ? null : widget.managerName, onBack: () => Navigator.pop(context)),
                Expanded(
                  child: RefreshIndicator(
                    color: DJ.teal,
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      children: [
                        Reveal(
                          child: Row(
                            children: [
                              IconTile(Symbols.support_agent_rounded, size: 52, radius: 16, bg: DJ.goldSoft, fg: DJ.goldDeep),
                              const SizedBox(width: 14),
                              Expanded(child: Text('Ask your partner manager', style: djDisplay(23))),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Reveal(
                          index: 1,
                          child: Text(
                            'Stuck with the app, a job or a customer? Ask $who. They have 48 hours to answer, and you also get the answer by SMS.',
                            style: dj(14.5, color: DJ.mute, height: 1.5),
                          ),
                        ),
                        if (_transfer != null) ...[const SizedBox(height: 16), _TransferCard(t: _transfer!)],
                        const SizedBox(height: 18),
                        Reveal(index: 2, child: _form(waiting)),
                        const SizedBox(height: 8),
                        SectionLabel('Your questions', top: 18),
                        if (_loading && _list == null)
                          for (var i = 0; i < 2; i++) Padding(padding: const EdgeInsets.only(bottom: 10), child: Shimmer(height: 110, radius: 20))
                        else if (_loadError != null && _list == null)
                          _Retry(text: _loadError!, onRetry: _load)
                        else if ((_list ?? const []).isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Column(
                              children: [
                                Icon(Symbols.forum_rounded, size: 44, color: DJ.faint),
                                const SizedBox(height: 8),
                                Text('No questions yet.', style: dj(14.5, weight: 700, color: DJ.mute)),
                              ],
                            ),
                          )
                        else
                          for (final (i, r) in _list!.indexed)
                            Rise(key: ValueKey(r['id'] ?? i), index: i.clamp(0, 6), child: _RequestCard(r: r)),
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

  Widget _form(Map<String, dynamic>? waiting) {
    if (_noManager) {
      return DjCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Symbols.person_off_rounded, color: DJ.goldInk),
                const SizedBox(width: 8),
                Expanded(child: Text(_sendError ?? 'You don’t have an active partner manager.', style: dj(14, weight: 700, color: DJ.goldInk, height: 1.4))),
              ],
            ),
            const SizedBox(height: 12),
            DjButton('Call D-JOBS support', icon: Symbols.call_rounded, onPressed: callSupport),
          ],
        ),
      );
    }
    if (waiting != null) {
      final due = _when(waiting['due_at']);
      return DjCard(
        color: DJ.goldSoft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Symbols.hourglass_top_rounded, color: DJ.goldInk),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your last question is waiting for an answer${due.isEmpty ? '' : ' (due $due)'}. You can ask again once it’s answered.',
                style: dj(13.5, weight: 650, color: DJ.goldInk, height: 1.45),
              ),
            ),
          ],
        ),
      );
    }
    final short = _tried && _len < _min;
    return DjCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjInput(
            controller: _text,
            hint: 'e.g. A customer wants me to come back for more work. What should I do?',
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(_max)],
            error: short ? 'Write at least $_min letters' : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerRight, child: Text('$_len / $_max', style: dj(12, color: DJ.mute))),
          if (_sendError != null) ...[const SizedBox(height: 10), ErrorBanner(_sendError!)],
          const SizedBox(height: 4),
          DjButton(
            _sending ? 'Sending…' : 'Send',
            icon: Symbols.send_rounded,
            loading: _sending,
            onPressed: _sending || _len == 0 ? null : _send,
          ),
        ],
      ),
    );
  }
}

class _TransferCard extends StatelessWidget {
  const _TransferCard({required this.t});
  final Map<String, dynamic> t;
  @override
  Widget build(BuildContext context) {
    final by = _s(t['supported_by']);
    final (icon, text) = switch (_s(t['status'])) {
      'offering' => (Symbols.swap_horiz_rounded, 'Your partner manager is far away, so we’re asking another partner manager to support you. We’ll SMS you.'),
      'active' => (Symbols.handshake_rounded, '${by.isEmpty ? 'Another partner manager' : by} is now supporting you. Your own partner manager stays the same.'),
      'support' => (Symbols.support_agent_rounded, 'D-JOBS support is helping you for now. We’ll SMS you.'),
      _ => (Symbols.info_rounded, by.isEmpty ? 'Your support has changed. We’ll SMS you.' : '$by is supporting you.'),
    };
    return Rise(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(18)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: DJ.teal),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: dj(13.5, weight: 650, color: DJ.teal, height: 1.45))),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.r});
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final status = _s(r['status']), overdue = r['overdue'] == true, answer = _s(r['answer']);
    final (label, tone) = switch (status) {
      'open' when overdue => ('LATE', PillTone.red),
      'open' => ('WAITING', PillTone.gold),
      'answered' => ('ANSWERED', PillTone.teal),
      'transfer' => ('PASSED ON', PillTone.navy),
      _ => ('CLOSED', PillTone.neutral),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DjCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Pill(label, tone: tone),
                const Spacer(),
                Text(_when(r['created_at']), style: dj(12, color: DJ.mute)),
              ],
            ),
            const SizedBox(height: 10),
            Text(_s(r['message']), style: dj(14.5, height: 1.45)),
            if (status == 'open' && _when(r['due_at']).isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                overdue ? 'The 48 hours have passed. D-JOBS has been told.' : 'Answer due by ${_when(r['due_at'])}',
                style: dj(12.5, weight: 650, color: overdue ? DJ.red : DJ.goldInk),
              ),
            ],
            if (answer.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Symbols.reply_rounded, size: 16, color: DJ.teal),
                        const SizedBox(width: 6),
                        Text('Answer', style: dj(12.5, weight: 800, color: DJ.teal)),
                        const Spacer(),
                        Text(_when(r['answered_at']), style: dj(11.5, color: DJ.teal)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(answer, style: dj(14, color: DJ.navy, height: 1.45)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      children: [
        Icon(Symbols.cloud_off_rounded, size: 40, color: DJ.faint),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: dj(14, color: DJ.mute, height: 1.4)),
        const SizedBox(height: 12),
        DjButton('Try again', variant: BtnVariant.secondary, expand: false, icon: Symbols.refresh_rounded, onPressed: onRetry),
      ],
    ),
  );
}
