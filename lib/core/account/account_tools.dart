import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/support/support.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// Help & support: call D-JOBS, or send a message that Support answers.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, required this.artisan});
  final bool artisan;
  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  late final _name = TextEditingController(
    text: context.read<AccountStore>().name,
  );
  late final _phone = TextEditingController(
    text: _local(context.read<AccountStore>().phone),
  );
  final _msg = TextEditingController();
  bool _busy = false, _sent = false;
  String? _error;

  static String _local(String p) {
    final d = p.replaceAll(RegExp(r'\D'), '');
    return d.startsWith('233') && d.length == 12 ? '0${d.substring(3)}' : d;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _msg]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ok =>
      _name.text.trim().length >= 2 &&
      RegExp(r'^0\d{9}$').hasMatch(_phone.text.replaceAll(' ', '')) &&
      _msg.text.trim().length >= 10;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().sendEnquiry({
        'kind': widget.artisan ? 'artisan' : 'household',
        'name': _name.text.trim(),
        'phone': _phone.text.replaceAll(' ', ''),
        'message': _msg.text.trim(),
      });
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted)
        setState(
          () => _error = e.status == 429
              ? 'You’ve sent a few messages already. Please call us instead.'
              : e.message,
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(title: 'Help & support', onBack: () => Navigator.pop(context)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
              children: [
                Reveal(
                  child: DjCard(
                    color: DJ.tealSoft,
                    child: Row(
                      children: [
                        IconTile(
                          Symbols.support_agent_rounded,
                          size: 48,
                          radius: 24,
                          bg: DJ.white,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Call D-JOBS support',
                                style: dj(15.5, weight: 800),
                              ),
                              Text(
                                '$supportNumber · every day, 7 am to 9 pm',
                                style: dj(13, color: DJ.mute),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DjButton(
                  'Call $supportNumber',
                  icon: Symbols.call_rounded,
                  onPressed: callSupport,
                ),
                SectionLabel('Or send us a message'),
                AnimatedSwitcher(
                  duration: Duration(milliseconds: calm(context) ? 0 : 320),
                  child: _sent
                      ? Column(
                          key: const ValueKey('sent'),
                          children: [
                            const Center(
                              child: SizedBox.square(
                                dimension: 96,
                                child: SuccessMark(size: 96),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text('Message sent', style: djDisplay(22)),
                            const SizedBox(height: 6),
                            Text(
                              'Support will call or text you back on ${_phone.text}.',
                              textAlign: TextAlign.center,
                              style: dj(14, color: DJ.mute),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey('form'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DjField(
                              label: 'Your name',
                              child: DjInput(
                                controller: _name,
                                onChanged: (_) => setState(() {}),
                                textCapitalization: TextCapitalization.words,
                              ),
                            ),
                            DjField(
                              label: 'Phone to reach you',
                              child: DjInput(
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            DjField(
                              label: 'How can we help?',
                              helper: 'For a problem with a job, report it on the job instead, so we can see the details.',
                              child: DjInput(
                                controller: _msg,
                                maxLines: 5,
                                minLines: 3,
                                hint: 'Tell us what happened',
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  _error!,
                                  style: dj(13.5, color: DJ.red),
                                ),
                              ),
                            DjButton(
                              'Send message',
                              icon: Symbols.send_rounded,
                              loading: _busy,
                              onPressed: _ok && !_busy ? _send : null,
                            ),
                          ],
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

/// Closing the account: shows what is still open, word for word, then closes for good.
class CloseAccountScreen extends StatefulWidget {
  const CloseAccountScreen({super.key, required this.onClosed});

  /// Signs this side out once the account is closed.
  final Future<void> Function() onClosed;
  @override
  State<CloseAccountScreen> createState() => _CloseAccountScreenState();
}

class _CloseAccountScreenState extends State<CloseAccountScreen> {
  late Future<Json> _state = context.read<DjobsApi>().getClosure();
  final _reason = TextEditingController(), _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().closeAccount(
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      await widget.onClosed();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
        if (e.status == 409)
          _state = context
              .read<DjobsApi>()
              .getClosure(); // something is open again
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(
            title: 'Close my account',
            onBack: () => Navigator.pop(context),
          ),
          Expanded(
            child: FutureBuilder<Json>(
              future: _state,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        snap.error is ApiException
                            ? (snap.error as ApiException).message
                            : 'Couldn’t check your account.',
                        textAlign: TextAlign.center,
                        style: dj(14, color: DJ.mute),
                      ),
                    ),
                  );
                }
                if (!snap.hasData) return Center(child: Spinner());
                final d = (snap.data!['data'] as Json?) ?? snap.data!;
                final can = d['can_close'] == true;
                final blockers = [
                  for (final b in (d['blockers'] as List? ?? const [])) '$b',
                ];
                final days = (d['erase_after_days'] as num?)?.toInt() ?? 30;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                  children: [
                    Reveal(
                      child: DjCard(
                        color: DJ.redSoft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'This can’t be undone',
                              style: dj(16, weight: 800, color: DJ.red),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Your account closes straight away and you’re signed out on every phone. Your personal details are erased after $days days. Payment and tax records are kept, without your name or phone number.',
                              style: dj(13.5, color: DJ.navy, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!can) ...[
                      SectionLabel('Finish these first'),
                      for (final (i, b) in blockers.indexed)
                        Reveal(
                          index: i + 1,
                          child: DjCard(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Symbols.pending_actions_rounded,
                                  color: DJ.goldDeep,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(b, style: dj(14, height: 1.45)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Need help? Call $supportNumber.',
                        style: dj(13, color: DJ.mute),
                      ),
                    ] else ...[
                      SectionLabel('Why are you leaving? (optional)'),
                      DjInput(
                        controller: _reason,
                        maxLines: 3,
                        minLines: 2,
                        hint: 'It helps us do better',
                      ),
                      SectionLabel('Type CLOSE to confirm'),
                      DjInput(
                        controller: _confirm,
                        mono: true,
                        textCapitalization: TextCapitalization.characters,
                        hint: 'CLOSE',
                        onChanged: (_) => setState(() {}),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(_error!, style: dj(13.5, color: DJ.red)),
                        ),
                      const SizedBox(height: 16),
                      DjButton(
                        'Close my account',
                        variant: BtnVariant.danger,
                        loading: _busy,
                        onPressed:
                            _confirm.text.trim().toUpperCase() == 'CLOSE' &&
                                !_busy
                            ? _close
                            : null,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// An artisan asks to change their name, Ghana Card or MoMo number. Staff approve it first;
/// the artisan gets an SMS when it's done.
class DetailChangeScreen extends StatefulWidget {
  const DetailChangeScreen({super.key});
  @override
  State<DetailChangeScreen> createState() => _DetailChangeScreenState();
}

class _DetailChangeScreenState extends State<DetailChangeScreen> {
  String _what = 'name';
  String _network = 'mtn';
  final _value = TextEditingController(), _why = TextEditingController();
  bool _busy = false, _sent = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _why.dispose();
    super.dispose();
  }

  bool get _ok =>
      switch (_what) {
        'ghana_card' => RegExp(
          r'^GHA-\d{9}-\d$',
        ).hasMatch(_value.text.trim().toUpperCase()),
        'momo' => RegExp(r'^0\d{9}$').hasMatch(_value.text.replaceAll(' ', '')),
        _ => _value.text.trim().split(RegExp(r'\s+')).length >= 2,
      } &&
      _why.text.trim().length >= 10;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().requestDetailChange({
        if (_what == 'name') 'full_name': _value.text.trim(),
        if (_what == 'ghana_card')
          'ghana_card_no': _value.text.trim().toUpperCase(),
        if (_what == 'momo')
          'momo': {
            'network': _network,
            'number': _value.text.replaceAll(' ', ''),
          },
        'reason': _why.text.trim(),
      });
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted) {
        if (await handleFaceCheckError(context, e)) return;
        setState(
          () => _error = e.fields.isEmpty
              ? e.message
              : e.fields.values.expand((v) => v).join('\n'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(
            title: 'Change my details',
            onBack: () => Navigator.pop(context),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
              children: _sent
                  ? [
                      const SizedBox(height: 30),
                      const Center(
                        child: SizedBox.square(
                          dimension: 104,
                          child: SuccessMark(size: 104),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Request sent',
                        textAlign: TextAlign.center,
                        style: djDisplay(24),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'D-JOBS staff check it first. You’ll get an SMS when it’s done.',
                        textAlign: TextAlign.center,
                        style: dj(14, color: DJ.mute, height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      DjButton('Done', onPressed: () => Navigator.pop(context)),
                    ]
                  : [
                      Text(
                        'These are on your ID card and payouts, so D-JOBS checks them before they change.',
                        style: dj(14, color: DJ.mute, height: 1.5),
                      ),
                      SectionLabel('What should change?'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (k, l) in const [
                            ('name', 'My name'),
                            ('ghana_card', 'Ghana Card'),
                            ('momo', 'MoMo number'),
                          ])
                            DjChip(
                              l,
                              active: _what == k,
                              onTap: () => setState(() {
                                _what = k;
                                _value.text = '';
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_what == 'momo')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final (k, l) in const [
                                ('mtn', 'MTN'),
                                ('telecel', 'Telecel'),
                                ('airteltigo', 'AirtelTigo'),
                              ])
                                DjChip(
                                  l,
                                  active: _network == k,
                                  onTap: () => setState(() => _network = k),
                                ),
                            ],
                          ),
                        ),
                      DjField(
                        label: switch (_what) {
                          'ghana_card' => 'New Ghana Card number',
                          'momo' => 'New MoMo number (in your name)',
                          _ => 'Your full name, as on your Ghana Card',
                        },
                        child: DjInput(
                          controller: _value,
                          mono: _what != 'name',
                          hint: switch (_what) {
                            'ghana_card' => 'GHA-123456789-0',
                            'momo' => '024 123 4567',
                            _ => 'Kwame Mensah',
                          },
                          keyboardType: _what == 'momo'
                              ? TextInputType.phone
                              : TextInputType.text,
                          textCapitalization: _what == 'name'
                              ? TextCapitalization.words
                              : TextCapitalization.characters,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      DjField(
                        label: 'Why? (at least 10 characters)',
                        child: DjInput(
                          controller: _why,
                          maxLines: 2,
                          minLines: 1,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(_error!, style: dj(13.5, color: DJ.red)),
                        ),
                      DjButton(
                        'Send for approval',
                        loading: _busy,
                        onPressed: _ok && !_busy ? _send : null,
                      ),
                    ],
            ),
          ),
        ],
      ),
    ),
  );
}
