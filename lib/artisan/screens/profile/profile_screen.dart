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
import 'package:djobs/core/cases/report_problem_screen.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';
import 'package:djobs/artisan/widgets/reference_status.dart';
import 'package:djobs/artisan/screens/profile/help_requests_screen.dart';
import 'package:djobs/artisan/screens/profile/my_skills_screen.dart';
import 'package:djobs/core/auth/profile_photo.dart';
import 'package:djobs/artisan/widgets/auth_widgets.dart';
import 'package:djobs/artisan/models/registration_options.dart' show tradeIcon;

/// My card, registry details, appearance and sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.asTab = false});

  /// Shown as the Profile tab of the bottom bar (no back button, room for the bar).
  final bool asTab;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<SessionStore>().me;
    if (me == null) return const Scaffold();
    // Only a full GHA-#########-# is masked; anything shorter (or nothing) shows a dash.
    final g = me.ghanaCard.trim().toUpperCase();
    final card = RegExp(r'^GHA-\d{9}-\d$').hasMatch(g)
        ? '${g.substring(0, 6)}•••••-${g.substring(g.length - 1)}'
        : '—';
    String or(String v) => v.trim().isEmpty ? '—' : v;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: DJ.teal,
          onRefresh: () => refreshArtisan(context),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 0, 20, asTab ? 120 : 30),
            children: [
              Transform.translate(
                offset: Offset(asTab ? 0 : -20, 0),
                child: TopBar(
                  title: asTab ? 'Profile' : 'My card',
                  onBack: asTab ? null : () => Navigator.pop(context),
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
                photoUrl: me.photoUrl,
                onPhotoTap: me.photoUrl?.isNotEmpty == true
                    ? () => viewPhoto(
                        context,
                        NetworkImage(me.photoUrl!),
                        title: 'Profile picture',
                        canRemove: false,
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              const ArtisanProfilePhotoCard(),
              if (context.watch<AccountStore>().user != null &&
                  me.pendingChange != null) ...[
                const SizedBox(height: 12),
                SectionLabel('Changes awaiting review'),
                _PendingChange(change: me.pendingChange!, currentName: me.name),
              ],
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
                    MoneyRow('Registry ID', or(me.regId)),
                    MoneyRow(
                      me.trades.length > 1 ? 'Services' : 'Service',
                      me.trades.isEmpty
                          ? me.trade
                          : me.trades.map((t) => t.name).join(', '),
                    ),
                    MoneyRow('Ghana Card', card),
                    MoneyRow(
                      'Service areas',
                      or(me.areas.take(3).join(', ') + (me.areas.length > 3 ? ' +${me.areas.length - 3}' : '')),
                    ),
                    MoneyRow('Experience', '${me.years} year${me.years == 1 ? '' : 's'}'),
                    if (me.partnerManagerName.isNotEmpty)
                      MoneyRow(
                        'Partner manager',
                        me.partnerManagerName +
                            (me.partnerManagerCode.isEmpty
                                ? ''
                                : ' · ${me.partnerManagerCode}'),
                      ),
                    const ReferenceProfileLine(),
                    MoneyRow('Status', 'Verified'),

                  ],
                ),
              ),
              const SizedBox(height: 10),
              Reveal(index: 1, child: _PartnerManagerChange(me: me)),
              if (context.watch<AccountStore>().user != null) ...[
                SectionLabel('What customers say'),
                _Reviews(me: me),
              ],
              const SizedBox(height: 12),
              SectionLabel(
                'My services & skills',
                trailing: Tap(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MySkillsScreen()),
                  ),
                  child: Text('Edit', style: dj(13.5, weight: 750, color: DJ.teal)),
                ),
              ),
              _MyTrades(me: me),
              const SizedBox(height: 20),
              const _Appearance(),
              const SizedBox(height: 20),
              if (context.watch<AccountStore>().user != null) ...[
                DjButton(
                  'Ask your partner manager for help',
                  variant: BtnVariant.secondary,
                  icon: Symbols.support_agent_rounded,
                  onPressed: () => djPush(context, HelpRequestsScreen(managerName: me.partnerManagerName)),
                ),
                const SizedBox(height: 10),
              ],
              DjButton(
                'Report a problem',

                variant: BtnVariant.secondary,
                icon: Symbols.flag_rounded,
                onPressed: () =>
                    djPush(context, const ReportsScreen(artisan: true)),
              ),
              const SizedBox(height: 10),
              if (context.watch<AccountStore>().user != null) ...[
                DjButton(
                  'My services, skills & areas',
                  variant: BtnVariant.secondary,
                  icon: Symbols.handyman_rounded,
                  onPressed: () => djPush(context, const EditWorkScreen()),
                ),
                const SizedBox(height: 10),
                if (me.pendingChange == null)
                  DjButton(
                    'Change my name, Ghana Card or MoMo',
                    variant: BtnVariant.secondary,
                    icon: Symbols.badge_rounded,
                    onPressed: () async {
                      await djPush(context, const DetailChangeScreen());
                      if (!context.mounted) return;
                      try {
                        final p =
                            (await context
                                    .read<DjobsApi>()
                                    .getMyArtisanProfile())['artisan']
                                as Json?;
                        if (p != null && context.mounted) {
                          context.read<SessionStore>().updateFromServerProfile(
                            p,
                          );
                        }
                      } on ApiException catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: DJ.red,
                            content: Text(e.detailForUi),
                          ),
                        );
                      }
                    },
                  ),
                const SizedBox(height: 10),
              ],
              DjButton(
                'Help & support',
                variant: BtnVariant.secondary,
                icon: Symbols.support_agent_rounded,
                onPressed: () =>
                    djPush(context, const HelpScreen(artisan: true)),
              ),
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
                    onTap: () => djPush(
                      context,
                      CloseAccountScreen(
                        onClosed: () => context.read<SessionStore>().signOut(),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Close my account',
                        style: dj(13.5, weight: 650, color: DJ.mute),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  storeBuild ? 'D-JOBS Artisan' : 'D-JOBS Artisan · v0.1 demo',
                  style: dj(12, color: DJ.faint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PartnerManagerChange extends StatefulWidget {
  const _PartnerManagerChange({required this.me});
  final ArtisanProfile me;

  @override
  State<_PartnerManagerChange> createState() => _PartnerManagerChangeState();
}

class _PartnerManagerChangeState extends State<_PartnerManagerChange> {
  bool _busy = false;

  Future<void> _withdraw(String id) async {
    setState(() => _busy = true);
    try {
      final response = await context
          .read<DjobsApi>()
          .withdrawPartnerManagerChange(id);
      if (!mounted) return;
      final artisan = response['artisan'] is Map
          ? Map<String, dynamic>.from(response['artisan'] as Map)
          : null;
      if (artisan != null) {
        context.read<SessionStore>().updateFromServerProfile(artisan);
      } else {
        await refreshArtisan(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: DJ.red,
            content: Text(e.detailForUi),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dateLabel(String? date) {
    if (date == null || date.isEmpty) return '';
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.me.partnerManagerChange;
    final status = change?['status'] as String?;
    final waiting = status == 'waiting';
    final allowedFrom = widget.me.partnerManagerChangeAllowedFrom;
    final to = change?['to'] is Map
        ? Map<String, dynamic>.from(change!['to'] as Map)
        : const <String, dynamic>{};
    final targetName =
        (to['business_name'] as String?)?.trim().isNotEmpty == true
        ? to['business_name'] as String
        : (to['name'] as String?) ?? 'New partner manager';
    final targetCode = to['account_code'] as String?;

    return DjCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (waiting) ...[
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: DJ.gold.withValues(alpha: .14),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Symbols.hourglass_top_rounded,
                    color: DJ.gold,
                    fill: 1,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Waiting for D-JOBS', style: dj(14.5, weight: 750)),
                      const SizedBox(height: 2),
                      Text(
                        targetName +
                            (targetCode == null || targetCode.isEmpty
                                ? ''
                                : ' · $targetCode'),
                        style: dj(12.5, color: DJ.mute, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: DjButton(
                _busy ? 'Withdrawing…' : 'Withdraw request',
                loading: _busy,
                variant: BtnVariant.secondary,
                icon: Symbols.undo_rounded,
                onPressed: _busy ? null : () => _withdraw('${change!['id']}'),
              ),
            ),
          ] else ...[
            if (status == 'approved' || status == 'rejected') ...[
              Text(
                status == 'approved'
                    ? 'Partner manager change approved'
                    : 'Partner manager change rejected',
                style: dj(14, weight: 750),
              ),
              if (status == 'rejected' &&
                  (change?['decision_note'] as String?)?.isNotEmpty ==
                      true) ...[
                const SizedBox(height: 4),
                Text(
                  '${change!['decision_note']}',
                  style: dj(12.5, color: DJ.mute, height: 1.35),
                ),
              ],
              const SizedBox(height: 10),
            ],
            DjButton(
              'Change partner manager',
              variant: BtnVariant.secondary,
              icon: Symbols.support_agent_rounded,
              onPressed: allowedFrom != null
                  ? null
                  : () async {
                      await djPush(context, const ChangePartnerManagerScreen());
                      if (!context.mounted) return;
                      await refreshArtisan(context);
                    },
            ),
            if (allowedFrom != null) ...[
              const SizedBox(height: 8),
              Text(
                'You can ask again from ${_dateLabel(allowedFrom)}.',
                textAlign: TextAlign.center,
                style: dj(12.5, color: DJ.mute),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class ChangePartnerManagerScreen extends StatefulWidget {
  const ChangePartnerManagerScreen({super.key});

  @override
  State<ChangePartnerManagerScreen> createState() =>
      _ChangePartnerManagerScreenState();
}

class _ChangePartnerManagerScreenState
    extends State<ChangePartnerManagerScreen> {
  final _code = TextEditingController();
  final _reason = TextEditingController();
  Timer? _debounce;
  String _checkValue = '';
  Json? _partner;
  String? _confirmedCode;
  String? _partnerError, _reasonError, _generalError;
  bool _checking = false;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _code.dispose();
    _reason.dispose();
    super.dispose();
  }

  String _alphanumeric(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  void _codeChanged(String value) {
    _debounce?.cancel();
    final normalized = _alphanumeric(value);
    if (_confirmedCode != null &&
        normalized != _alphanumeric(_confirmedCode!)) {
      setState(() {
        _confirmedCode = null;
        _partner = null;
        _partnerError = null;
        _generalError = null;
      });
    }
    if (normalized.length < 10 || normalized == _checkValue || _checking) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _check(value));
  }

  Future<void> _check(String value) async {
    final normalized = _alphanumeric(value);
    if (!mounted || normalized.length < 10) return;
    _checkValue = normalized;
    setState(() {
      _checking = true;
      _partnerError = null;
      _generalError = null;
    });
    try {
      final response = await context.read<DjobsApi>().checkPartnerCode(
        value.trim(),
      );
      if (!mounted) return;
      setState(() {
        _partner = response['data'] is Map
            ? Map<String, dynamic>.from(response['data'] as Map)
            : null;
        _confirmedCode = null;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _partner = null;
          _confirmedCode = null;
          _partnerError = e.fields['partner_code']?.firstOrNull;
          _generalError = _partnerError == null ? e.detailForUi : null;
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _send() async {
    if (_confirmedCode == null ||
        _reason.text.trim().length < 10 ||
        _reason.text.trim().length > 500 ||
        _busy) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _partnerError = null;
      _reasonError = null;
      _generalError = null;
    });
    try {
      final response = await context
          .read<DjobsApi>()
          .requestPartnerManagerChange(_confirmedCode!, _reason.text.trim());
      if (!mounted) return;
      final artisan = response['artisan'] is Map
          ? Map<String, dynamic>.from(response['artisan'] as Map)
          : null;
      if (artisan != null) {
        context.read<SessionStore>().updateFromServerProfile(artisan);
      }
      setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _partnerError = e.fields['partner_code']?.firstOrNull;
          _reasonError = e.fields['reason']?.firstOrNull;
          _generalError = _partnerError == null && _reasonError == null
              ? e.detailForUi
              : null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final partnerName =
        (_partner?['business_name'] as String?)?.trim().isNotEmpty == true
        ? _partner!['business_name'] as String
        : (_partner?['name'] as String?) ?? 'Partner manager';
    final partnerCode = _partner?['account_code'] as String?;
    final reasonLength = _reason.text.trim().length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(
              title: 'Change partner manager',
              onBack: _busy ? null : () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
                          'D-JOBS staff must approve it. Your partner manager stays the same until then.',
                          textAlign: TextAlign.center,
                          style: dj(14, color: DJ.mute, height: 1.5),
                        ),
                        const SizedBox(height: 20),
                        DjButton(
                          'Done',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ]
                    : [
                        Reveal(
                          child: Text(
                            'Enter the code given to you by the partner manager you want.',
                            style: dj(14, color: DJ.mute, height: 1.5),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Reveal(
                          index: 1,
                          child: DjField(
                            label: 'Partner code',
                            helper: 'Letters, numbers, spaces and dashes are accepted.',
                            child: DjInput(
                              controller: _code,
                              hint: 'GA-AMA-0001-5',
                              prefixIcon: Symbols.badge_rounded,
                              mono: true,
                              textCapitalization: TextCapitalization.characters,
                              onChanged: _codeChanged,
                              error: _partnerError,
                              suffix: _checking
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : _confirmedCode != null
                                  ? Icon(
                                      Symbols.check_circle_rounded,
                                      color: DJ.teal,
                                      fill: 1,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        if (_partner != null) ...[
                          DjCard(
                            padding: const EdgeInsets.all(14),
                            border: DJ.teal,
                            borderWidth: 1.5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Is this your partner manager?',
                                  style: dj(14, weight: 800),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  partnerName +
                                      (partnerCode == null ||
                                              partnerCode.isEmpty
                                          ? ''
                                          : ' · $partnerCode'),
                                  style: dj(16, weight: 800),
                                ),
                                if (_confirmedCode == null) ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: DjButton(
                                          'Yes',
                                          icon: Symbols.check_rounded,
                                          onPressed: () => setState(() {
                                            _confirmedCode =
                                                partnerCode?.isNotEmpty == true
                                                ? partnerCode
                                                : _code.text.trim();
                                            _partnerError = null;
                                            _generalError = null;
                                          }),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: DjButton(
                                          'No',
                                          variant: BtnVariant.secondary,
                                          onPressed: () => setState(() {
                                            _partner = null;
                                            _confirmedCode = null;
                                            _code.clear();
                                            _checkValue = '';
                                          }),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        DjField(
                          label: 'Reason',
                          helper:
                              'Explain the change clearly. $reasonLength of 500 characters.',
                          child: DjInput(
                            controller: _reason,
                            hint: 'I have moved to Tema.',
                            maxLines: 4,
                            error: _reasonError,
                            onChanged: (_) => setState(() {}),
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        if (_generalError != null) ErrorBanner(_generalError!),
                      ],
              ),
            ),
            if (!_sent)
              FooterBar(
                child: DjButton(
                  'Send change request',
                  loading: _busy,
                  onPressed:
                      _confirmedCode != null &&
                          reasonLength >= 10 &&
                          reasonLength <= 500 &&
                          !_busy
                      ? _send
                      : null,
                ),
              ),
          ],
        ),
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

class _PendingChange extends StatefulWidget {
  const _PendingChange({required this.change, required this.currentName});

  final Json change;
  final String currentName;

  @override
  State<_PendingChange> createState() => _PendingChangeState();
}

class _PendingChangeState extends State<_PendingChange> {
  bool _busy = false;

  Future<void> _withdraw() async {
    final id = widget.change['id'];
    if (id is! String || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This request cannot be withdrawn right now. Refresh your profile and try again.',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await context.read<DjobsApi>().withdrawDetailChange(id);
      if (!mounted) return;
      context.read<SessionStore>().setPendingChange(
        (r['artisan'] as Json?)?['pending_detail_change'] as Json?,
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: DJ.red,
            content: Text(e.detailForUi),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.change['proposed'] is Map
        ? Map<String, dynamic>.from(widget.change['proposed'] as Map)
        : const <String, dynamic>{};
    final requestedName = p['full_name'] is String
        ? (p['full_name'] as String).trim()
        : '';
    final cardNumber = p['ghana_card_no'] as String?;
    final momo = p['momo'] is Map
        ? Map<String, dynamic>.from(p['momo'] as Map)
        : const <String, dynamic>{};
    final momoNumber = momo['number'] as String?;
    final title = requestedName.isNotEmpty
        ? 'Name change request in review'
        : 'Account detail request in review';

    return DjCard(
      color: DJ.goldSoft,
      border: Colors.transparent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: DJ.gold.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Symbols.hourglass_top_rounded,
                  color: DJ.goldInk,
                  fill: 1,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: dj(14.5, weight: 750)),
                    const SizedBox(height: 2),
                    Text(
                      'Submitted to D-JOBS for approval',
                      style: dj(12.5, color: DJ.mute, height: 1.35),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: DJ.gold.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'IN REVIEW',
                  style: dj(10.5, weight: 800, color: DJ.goldInk),
                ),
              ),
            ],
          ),
          if (requestedName.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ChangeLine(label: 'Current name', value: widget.currentName),
            const SizedBox(height: 6),
            _ChangeLine(label: 'Requested name', value: requestedName),
          ],
          if (cardNumber != null && cardNumber.isNotEmpty) ...[
            const SizedBox(height: 6),
            _ChangeLine(label: 'Ghana Card', value: _maskGhanaCard(cardNumber)),
          ],
          if (momoNumber != null && momoNumber.isNotEmpty) ...[
            const SizedBox(height: 6),
            _ChangeLine(label: 'MoMo number', value: _maskPhone(momoNumber)),
          ],
          const SizedBox(height: 10),
          Text(
            'Your current details stay active until approved. We’ll send you an SMS when there’s an update.',
            style: dj(12.5, color: DJ.mute, height: 1.4),
          ),
          const SizedBox(height: 10),
          DjButton(
            _busy ? 'Withdrawing…' : 'Withdraw request',
            height: 42,
            variant: BtnVariant.secondary,
            icon: Symbols.undo_rounded,
            loading: _busy,
            onPressed: _busy ? null : _withdraw,
          ),
        ],
      ),
    );
  }

  String _maskGhanaCard(String value) {
    final parts = value.split('-');
    return parts.length == 3
        ? '${parts.first}-•••••••••-${parts.last}'
        : _maskPhone(value);
  }

  String _maskPhone(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    final lastTwo = digits.length < 2
        ? digits
        : digits.substring(digits.length - 2);
    return '••••••••$lastTwo';
  }
}

class _ChangeLine extends StatelessWidget {
  const _ChangeLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 112,
        child: Text(label, style: dj(12.5, color: DJ.mute)),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: dj(13, weight: 700),
        ),
      ),
    ],
  );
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
            Expanded(
              child: Text(
                'No reviews yet. Customers rate you after each job, and their reviews show here.',
                style: dj(13.5, color: DJ.mute, height: 1.4),
              ),
            ),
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
                            SizedBox(
                              width: 12,
                              child: Text('$s', style: dj(11, color: DJ.mute)),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value:
                                      (me.ratingBreakdown['$s'] ?? 0) / total,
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
          Text(
            '$total rating${total == 1 ? '' : 's'} · ${me.jobsDone ?? 0} job${me.jobsDone == 1 ? '' : 's'} done',
            style: dj(12.5, color: DJ.mute),
          ),
          for (final r in me.reviews.take(5)) ...[
            Divider(height: 22, color: DJ.line),
            Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Icon(
                    Symbols.star_rounded,
                    size: 15,
                    fill: i < ((r['rating'] as num?) ?? 0) ? 1 : 0,
                    color: DJ.gold,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${r['service'] ?? ''}${r['date'] != null ? ' · ${r['date']}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: dj(12, color: DJ.mute),
                  ),
                ),
              ],
            ),
            if ((r['review'] as String?)?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 4),
              Text('“${r['review']}”', style: dj(13.5, height: 1.45)),
            ],
            if ((r['tags'] as List?)?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in r['tags'] as List)
                    Pill('$t', tone: PillTone.neutral),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// The artisan's trades with their skills; skills waiting for approval are marked.
class _MyTrades extends StatelessWidget {
  const _MyTrades({required this.me});
  final ArtisanProfile me;

  @override
  Widget build(BuildContext context) {
    final trades = me.trades;
    if (trades.isEmpty) {
      return DjCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const MySkillsScreen()),
        ),
        child: Row(
          children: [
            IconTile(Symbols.construction_rounded, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${me.skills.length + me.pendingSkills.length} skills · tap to manage',
                style: dj(14.5, weight: 700),
              ),
            ),
            Icon(Symbols.chevron_right_rounded, color: DJ.faint),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final (i, t) in trades.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Reveal(
              index: i,
              child: DjCard(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MySkillsScreen()),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconTile(tradeIcon(t.code), size: 40, fill: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name, style: dj(15, weight: 800)),
                              Text(
                                [
                                  if (i == 0) 'Main service',
                                  '${t.skills.length} skill${t.skills.length == 1 ? '' : 's'}',
                                  if (t.pendingCount > 0) '${t.pendingCount} waiting',
                                ].join(' · '),
                                style: dj(12.5, color: DJ.mute, weight: 650),
                              ),
                            ],
                          ),
                        ),
                        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
                      ],
                    ),
                    if (t.skills.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final sk in t.skills)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: sk.pending ? DJ.goldSoft : DJ.tealSoft,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (sk.pending) ...[
                                    Icon(Symbols.hourglass_top_rounded, size: 13, color: DJ.goldInk),
                                    const SizedBox(width: 4),
                                  ],
                                  Flexible(
                                    child: Text(
                                      sk.pending ? '${sk.name} · Waiting for approval' : sk.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: dj(12.5, weight: 700, color: sk.pending ? DJ.goldInk : DJ.teal),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
