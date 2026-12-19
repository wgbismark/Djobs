import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Reporting a problem with a job (API: POST /jobs/{job}/cases).
enum CaseType {
  dispute('We disagree about the job', Symbols.balance_rounded, holds: true),
  noShow('The other person didn’t come', Symbols.person_off_rounded, holds: true),
  quality('The work isn’t right', Symbols.build_circle_rounded),
  payment('Something’s wrong with the money', Symbols.payments_rounded),
  safety('I don’t feel safe', Symbols.health_and_safety_rounded);

  const CaseType(this.label, this.icon, {this.holds = false});
  final String label;
  final IconData icon;

  /// A dispute or a no-show freezes the job's money until it's settled.
  final bool holds;
}

enum CaseSide { customer, artisan }

class CaseMessage {
  final bool mine;
  final String body;
  final DateTime at = DateTime.now();
  CaseMessage(this.mine, this.body);
}

class DjCase {
  final String ref, jobId;
  final CaseSide side;
  final CaseType type;
  final messages = <CaseMessage>[];
  bool resolved = false;
  DjCase(this.ref, this.jobId, this.side, this.type);
}

class CaseStore extends ChangeNotifier {
  final cases = <DjCase>[];
  final _timers = <Timer>[];
  int _n = 42;

  List<DjCase> of(CaseSide side) => cases.where((c) => c.side == side).toList();

  /// Only one open case per job.
  DjCase? openFor(CaseSide side, String jobId) => cases.where((c) => c.side == side && c.jobId == jobId && !c.resolved).firstOrNull;

  bool held(CaseSide side, String jobId) => openFor(side, jobId)?.type.holds ?? false;

  DjCase open(CaseSide side, String jobId, CaseType type, String text) {
    final existing = openFor(side, jobId);
    if (existing != null) return existing;
    final c = DjCase('CS-${'${_n++}'.padLeft(5, '0')}', jobId, side, type)..messages.add(CaseMessage(true, text));
    cases.insert(0, c);
    notifyListeners();
    // SIM: support answers.
    _later(() => c.messages.add(CaseMessage(false, 'Thanks for telling us. We’re speaking to both of you and will reply here and by SMS.')));
    return c;
  }

  void reply(DjCase c, String text) {
    c.messages.add(CaseMessage(true, text));
    notifyListeners();
    _later(() => c.messages.add(CaseMessage(false, 'Got it, we’ve added that to your case.')));
  }

  /// SIM: staff close the case.
  void resolve(DjCase c) {
    c.resolved = true;
    c.messages.add(CaseMessage(false, 'We’ve settled this and the job carries on. Thank you for your patience.'));
    notifyListeners();
  }

  void _later(VoidCallback f) => _timers.add(
    Timer(const Duration(milliseconds: 2600), () {
      f();
      notifyListeners();
    }),
  );

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}

/// "Report a problem", or a way back into the case already open for this job.
class ReportButton extends StatelessWidget {
  const ReportButton({super.key, required this.side, required this.jobId});
  final CaseSide side;
  final String jobId;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CaseStore>().openFor(side, jobId);
    return Column(
      children: [
        if (c != null && c.type.holds)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(16)),
            child: Text('The money for this job is held until ${c.ref} is settled.', style: dj(14, weight: 650, color: DJ.goldInk, height: 1.4)),
          ),
        DjButton(
          c == null ? 'Report a problem' : 'Open your case ${c.ref}',
          variant: BtnVariant.ghost,
          height: 48,
          icon: c == null ? Symbols.flag_rounded : Symbols.forum_rounded,
          onPressed: () => djPush(
            context,
            c == null
                ? ReportScreen(side: side, jobId: jobId)
                : CaseScreen(item: c),
          ),
        ),
      ],
    );
  }
}

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.side, required this.jobId});
  final CaseSide side;
  final String jobId;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  CaseType? _type;
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final c = context.read<CaseStore>().open(widget.side, widget.jobId, _type!, _text.text.trim());
    HapticFeedback.mediumImpact();
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CaseScreen(item: c)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(onBack: () => Navigator.pop(context)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              children: [
                Text('What went wrong?', style: djDisplay(30)),
                const SizedBox(height: 20),
                for (final (i, t) in CaseType.values.indexed)
                  Reveal(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Tap(
                        onTap: () => setState(() => _type = t),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _type == t ? DJ.tealSoft : DJ.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _type == t ? DJ.teal : DJ.line, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Icon(t.icon, color: _type == t ? DJ.teal : DJ.mute),
                              const SizedBox(width: 14),
                              Expanded(child: Text(t.label, style: dj(15.5, weight: 700))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: DJ.sheetCurve,
                  alignment: Alignment.topCenter,
                  child: _type == null
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_type!.holds)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(2, 4, 2, 12),
                                child: Text('We’ll hold the money for this job while we look into it.', style: dj(14, weight: 650, color: DJ.goldInk, height: 1.4)),
                              ),
                            DjField(
                              label: 'Tell us what happened',
                              helper: _text.text.trim().length < 10 ? 'At least 10 characters.' : null,
                              child: DjInput(controller: _text, minLines: 4, maxLines: 8, onChanged: (_) => setState(() {})),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          FooterBar(
            child: DjButton('Send to D-JOBS', onPressed: _type != null && _text.text.trim().length >= 10 ? _send : null),
          ),
        ],
      ),
    ),
  );
}

class CaseListScreen extends StatelessWidget {
  const CaseListScreen({super.key, required this.side});
  final CaseSide side;
  @override
  Widget build(BuildContext context) {
    final list = context.watch<CaseStore>().of(side);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: 'Problems you reported', onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                children: [
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 70, horizontal: 20),
                      child: Column(
                        children: [
                          PopIn(child: IconTile(Symbols.sentiment_satisfied_rounded, size: 76, radius: 26)),
                          const SizedBox(height: 16),
                          Text('No problems reported', style: dj(18, weight: 800)),
                          const SizedBox(height: 6),
                          Text(
                            'If something goes wrong, open the job and choose Report a problem.',
                            textAlign: TextAlign.center,
                            style: dj(14.5, color: DJ.mute, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  for (final (i, c) in list.indexed)
                    Reveal(
                      index: i,
                      child: DjCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        onTap: () => djPush(context, CaseScreen(item: c)),
                        child: Row(
                          children: [
                            IconTile(c.type.icon),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.type.label, style: dj(15, weight: 750)),
                                  Text('${c.ref} · ${c.jobId}', style: dj(12.5, color: DJ.mute)),
                                ],
                              ),
                            ),
                            Pill(c.resolved ? 'Settled' : 'Open', tone: c.resolved ? PillTone.neutral : PillTone.gold),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CaseScreen extends StatefulWidget {
  const CaseScreen({super.key, required this.item});
  final DjCase item;
  @override
  State<CaseScreen> createState() => _CaseScreenState();
}

class _CaseScreenState extends State<CaseScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CaseStore>();
    final c = widget.item;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: c.ref,
              sub: '${c.resolved ? 'Settled' : 'Open'} · ${c.jobId}',
              onBack: () => Navigator.pop(context),
              trailing: c.resolved
                  ? null
                  : DjButton('Demo: settle', variant: BtnVariant.ghost, height: 40, expand: false, onPressed: () => store.resolve(c)),
            ),
            Expanded(
              child: ListView(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                children: [
                  for (final m in c.messages.reversed)
                    Reveal(
                      key: ObjectKey(m),
                      from: Offset(m.mine ? 30 : -30, 10),
                      child: Align(
                        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                          decoration: BoxDecoration(
                            color: m.mine ? DJ.tealSoft : DJ.sand,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!m.mine) Text('D-JOBS', style: dj(12.5, weight: 800, color: DJ.teal)),
                              Text(m.body, style: dj(15, height: 1.45)),
                              const SizedBox(height: 3),
                              Text(DateFormat('HH:mm').format(m.at), style: dj(11.5, color: DJ.mute)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            FooterBar(
              child: c.resolved
                  ? Text('This case is settled.', textAlign: TextAlign.center, style: dj(14.5, color: DJ.mute))
                  : Row(
                      children: [
                        Expanded(
                          child: DjInput(controller: _text, hint: 'Write to D-JOBS', onChanged: (_) => setState(() {})),
                        ),
                        const SizedBox(width: 10),
                        Semantics(
                          label: 'Send',
                          child: IconBtn(
                            Symbols.arrow_upward_rounded,
                            bg: _text.text.trim().isEmpty ? DJ.sand : DJ.teal,
                            color: _text.text.trim().isEmpty ? DJ.mute : Colors.white,
                            size: 50,
                            onTap: _text.text.trim().isEmpty
                                ? null
                                : () {
                                    store.reply(c, _text.text.trim());
                                    setState(_text.clear);
                                  },
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
