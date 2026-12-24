import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/face_check_screen.dart';
import 'package:djobs/core/hires/hire_detail_screen.dart';
import 'package:djobs/core/data/rules.dart' show cedi;
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class WorkOpportunitiesScreen extends StatefulWidget {
  const WorkOpportunitiesScreen({super.key});
  @override
  State<WorkOpportunitiesScreen> createState() =>
      _WorkOpportunitiesScreenState();
}

class _WorkOpportunitiesScreenState extends State<WorkOpportunitiesScreen> {
  late Future<List<Json>> _data;
  int _tab = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<List<Json>> _load() => Future.wait([
    context.read<DjobsApi>().getHireProfile(),
    context.read<DjobsApi>().getHireOptions(),
    context.read<DjobsApi>().listArtisanHires(),
    context.read<DjobsApi>().listShiftOffers(),
    context.read<DjobsApi>().listArtisanShifts(),
    context.read<DjobsApi>().listRoleInvitations(),
  ]);

  Future<void> _refresh() async {
    setState(() {
      _error = null;
      _data = _load();
    });
    await _data;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(title: 'Hires & shifts', onBack: () => Navigator.pop(context)),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final message = snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load work opportunities.';
                  return _ErrorPanel(message: message, onRetry: _refresh);
                }
                if (!snapshot.hasData) return Center(child: Spinner());
                final profile = _payload(snapshot.data![0]);
                final options = _payload(snapshot.data![1]);
                final hires =
                    (_payload(snapshot.data![2])['data'] as List? ?? const [])
                        .whereType<Json>()
                        .toList();
                final shiftOffers =
                    (_payload(snapshot.data![3])['data'] as List? ?? const [])
                        .whereType<Json>()
                        .toList();
                final shifts =
                    (_payload(snapshot.data![4])['data'] as List? ?? const [])
                        .whereType<Json>()
                        .toList();
                final roles =
                    (_payload(snapshot.data![5])['data'] as List? ?? const [])
                        .whereType<Json>()
                        .toList();
                final counts = [
                  hires.where((h) => h['status'] == 'offered').length,
                  shiftOffers.length +
                      shifts
                          .where(
                            (s) => ![
                              'paid',
                              'withdrawn',
                              'cancelled',
                            ].contains(s['status']),
                          )
                          .length,
                  roles.where((r) => r['status'] == 'sent').length,
                ];
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
                      child: SlideTabs(
                        labels: [
                          'Hires${counts[0] > 0 ? ' · ${counts[0]}' : ''}',
                          'Shifts${counts[1] > 0 ? ' · ${counts[1]}' : ''}',
                          'Roles${counts[2] > 0 ? ' · ${counts[2]}' : ''}',
                        ],
                        index: _tab,
                        onChanged: (i) => setState(() => _tab = i),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: DjCard(
                          color: DJ.redSoft,
                          child: Text(_error!, style: dj(13, color: DJ.red)),
                        ),
                      ),
                    Expanded(
                      child: switch (_tab) {
                        0 => _hireTab(profile, options, hires),
                        1 => _shiftTab(shiftOffers, shifts),
                        _ => _roleTab(roles),
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _hireTab(Json profile, Json options, List<Json> hires) {
    final types = (options['types'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    final rates = profile['rates'] is Json
        ? profile['rates'] as Json
        : const <String, dynamic>{};
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        Reveal(
          child: DjCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                      Symbols.home_work_rounded,
                      size: 42,
                      radius: 21,
                      bg: DJ.tealSoft,
                      fg: DJ.teal,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile['open'] == true
                                ? 'Open to household hires'
                                : 'Not looking for hires',
                            style: dj(15, weight: 750),
                          ),
                          Text(
                            '${rates.length} monthly rate${rates.length == 1 ? '' : 's'} set',
                            style: dj(12.5, color: DJ.mute),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _editHireProfile(profile, types),
                      child: const Text('Edit'),
                    ),
                  ],
                ),
                if (profile['background_checked'] == true) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Symbols.verified_user_rounded,
                        size: 16,
                        color: DJ.teal,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Background check verified',
                        style: dj(12.5, weight: 650, color: DJ.teal),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        SectionLabel('Offers & hires'),
        if (hires.isEmpty)
          DjCard(
            child: Text(
              'No hire offers yet. Keep your profile open to be considered by households.',
              style: dj(14, color: DJ.mute, height: 1.45),
            ),
          )
        else
          for (final (i, hire) in hires.indexed)
            Reveal(
              index: i,
              child: Tap(
                onTap: () async {
                  await djPush(
                    context,
                    HireDetailScreen(id: '${hire['id']}', worker: true),
                  );
                  if (mounted) _refresh();
                },
                child: _HireRow(
                  hire: hire,
                  busy: _busy,
                  onAction: (action) => _hireAction(hire, action),
                ),
              ),
            ),
      ],
    );
  }

  Widget _shiftTab(List<Json> offers, List<Json> shifts) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
    children: [
      DjCard(
        color: DJ.brandNavy,
        child: Row(
          children: [
            Icon(Symbols.qr_code_scanner_rounded, color: DJ.gold, size: 28),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                'Check in at the site using its changing QR code. Location is checked too.',
                style: dj(13, color: DJ.cream, height: 1.4),
              ),
            ),
          ],
        ),
      ),
      SectionLabel('Open offers'),
      if (offers.isEmpty)
        DjCard(
          child: Text(
            'No shift offers match your skills right now.',
            style: dj(14, color: DJ.mute),
          ),
        ),
      for (final (i, offer) in offers.indexed)
        Reveal(
          index: i,
          child: _ShiftOfferCard(
            item: offer,
            busy: _busy,
            onAccept: () => _runAction(
              () => context.read<DjobsApi>().acceptShift('${offer['id']}'),
            ),
          ),
        ),
      SectionLabel('Your shifts'),
      if (shifts.isEmpty)
        DjCard(
          child: Text(
            'Shifts you accept will appear here.',
            style: dj(14, color: DJ.mute),
          ),
        ),
      for (final (i, shift) in shifts.indexed)
        Reveal(
          index: i,
          child: _WorkerShiftCard(
            item: shift,
            busy: _busy,
            onAction: (action) => _shiftAction(shift, action),
          ),
        ),
    ],
  );

  Widget _roleTab(List<Json> roles) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
    children: [
      DjCard(
        color: DJ.brandNavy,
        child: Row(
          children: [
            Icon(Symbols.work_rounded, color: DJ.gold, size: 28),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                'Licensed agencies may share full-time roles that match your profile.',
                style: dj(13, color: DJ.cream, height: 1.4),
              ),
            ),
          ],
        ),
      ),
      SectionLabel('Full-time roles'),
      if (roles.isEmpty)
        DjCard(
          child: Text(
            'No role invitations yet.',
            style: dj(14, color: DJ.mute),
          ),
        ),
      for (final (i, role) in roles.indexed)
        Reveal(
          index: i,
          child: DjCard(
            margin: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${role['title'] ?? 'Full-time role'}',
                  style: dj(16, weight: 800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${role['employer'] ?? ''} · ${role['area'] ?? ''}',
                  style: dj(13, color: DJ.mute),
                ),
                const SizedBox(height: 10),
                Text(
                  '${cedi(((role['salary_min'] as num?) ?? 0) / 100)}–${cedi(((role['salary_max'] as num?) ?? 0) / 100)} / month',
                  style: dj(14, weight: 750, color: DJ.teal),
                ),
                if ('${role['benefits'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      '${role['benefits']}',
                      style: dj(12.5, color: DJ.mute),
                    ),
                  ),
                const SizedBox(height: 12),
                if (role['status'] == 'sent')
                  Row(
                    children: [
                      Expanded(
                        child: DjButton(
                          'Not interested',
                          variant: BtnVariant.secondary,
                          height: 42,
                          onPressed: _busy
                              ? null
                              : () => _runAction(
                                  () => context
                                      .read<DjobsApi>()
                                      .answerRoleInvitation(
                                        '${role['id']}',
                                        false,
                                      ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DjButton(
                          'I’m interested',
                          height: 42,
                          onPressed: _busy
                              ? null
                              : () => _runAction(
                                  () => context
                                      .read<DjobsApi>()
                                      .answerRoleInvitation(
                                        '${role['id']}',
                                        true,
                                      ),
                                ),
                        ),
                      ),
                    ],
                  )
                else
                  Pill(
                    '${role['status'] ?? 'Answered'}',
                    tone: PillTone.neutral,
                  ),
              ],
            ),
          ),
        ),
    ],
  );

  Future<void> _editHireProfile(Json profile, List<Json> types) async {
    final saved = await showDjSheet<Json>(
      context,
      scroll: true,
      builder: (_) => _HireProfileForm(profile: profile, types: types),
    );
    if (saved == null || !mounted) return;
    await _runAction(() => context.read<DjobsApi>().saveHireProfile(saved));
  }

  Future<void> _hireAction(Json hire, String action) async {
    final id = '${hire['id']}';
    await _runAction(
      () => switch (action) {
        'accept' => context.read<DjobsApi>().acceptHire(id),
        'decline' => context.read<DjobsApi>().declineHire(
          id,
          reason: 'Not available for this offer',
        ),
        'check-in' => _checkInHire(id),
        'end' => context.read<DjobsApi>().endHire(
          id,
          'Worker requested to end the hire',
        ),
        _ => Future<Json>.error(StateError('Unsupported hire action: $action')),
      },
    );
  }

  Future<Json> _checkInHire(String id) async {
    final p = await _position();
    if (!mounted)
      throw StateError('The screen was closed before check-in completed.');
    return context.read<DjobsApi>().checkInHire(id, p.latitude, p.longitude);
  }

  Future<void> _shiftAction(Json shift, String action) async {
    final place = '${shift['id']}';
    if (action.startsWith('rate:')) {
      await _runAction(
        () => context.read<DjobsApi>().rateCompany(
          place,
          int.parse(action.substring(5)),
        ),
      );
      return;
    }
    if (action == 'dispute') {
      final reason = await showDjSheet<String>(
        context,
        builder: (_) => const _DisputeForm(),
      );
      if (reason == null || !mounted) return;
      await _runAction(
        () => context.read<DjobsApi>().disputeTimesheet(place, reason),
      );
      return;
    }
    if (action == 'withdraw') {
      await _runAction(() => context.read<DjobsApi>().withdrawFromShift(place));
      return;
    }
    final code = await _siteCodeSheet(action == 'check-out');
    if (code == null || !mounted) return;
    final api = context.read<DjobsApi>();
    await _runAction(() async {
      final p = await _position();
      return action == 'check-in'
          ? api.checkInShift(place, code, p.latitude, p.longitude)
          : api.checkOutShift(place, code, p.latitude, p.longitude);
    });
  }

  Future<void> _runAction(Future<Json> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _refresh();
    } on ApiException catch (e) {
      if (mounted) {
        if (await handleFaceCheckError(context, e)) {
          await _runAction(action);
          return;
        }
        setState(() => _error = e.message);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _siteCodeSheet(bool checkout) async {
    final controller = TextEditingController();
    final code = await showDjSheet<String>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(checkout ? 'Check out' : 'Check in', style: djDisplay(24)),
            const SizedBox(height: 6),
            Text(
              'Scan or enter the current QR code shown at the site.',
              style: dj(14, color: DJ.mute),
            ),
            const SizedBox(height: 14),
            DjInput(
              controller: controller,
              hint: 'Site code',
              onChanged: (_) => setSheetState(() {}),
            ),
            const SizedBox(height: 16),
            DjButton(
              'Continue',
              onPressed: controller.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, controller.text.trim()),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return code;
  }

  Future<Position> _position() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const ApiException(
        0,
        'Allow location access to check in at the job site.',
      );
    }
    return Geolocator.getCurrentPosition();
  }
}

class _HireRow extends StatelessWidget {
  const _HireRow({
    required this.hire,
    required this.busy,
    required this.onAction,
  });
  final Json hire;
  final bool busy;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final status = '${hire['status'] ?? ''}';
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${hire['label'] ?? hire['type'] ?? 'Household hire'}',
                  style: dj(15, weight: 750),
                ),
              ),
              Pill(
                status,
                tone: status == 'active'
                    ? PillTone.teal
                    : status == 'offered'
                    ? PillTone.gold
                    : PillTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${hire['area'] ?? ''} · ${hire['start_time'] ?? ''}–${hire['end_time'] ?? ''}',
            style: dj(12.5, color: DJ.mute),
          ),
          if (status == 'offered') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DjButton(
                    'Decline',
                    height: 42,
                    variant: BtnVariant.secondary,
                    onPressed: busy ? null : () => onAction('decline'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DjButton(
                    'Accept offer',
                    height: 42,
                    onPressed: busy ? null : () => onAction('accept'),
                  ),
                ),
              ],
            ),
          ] else if (['active', 'trial'].contains(status)) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DjButton(
                    'Check in',
                    height: 42,
                    variant: BtnVariant.secondary,
                    onPressed: busy ? null : () => onAction('check-in'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DjButton(
                    'End hire',
                    height: 42,
                    variant: BtnVariant.danger,
                    onPressed: busy ? null : () => onAction('end'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ShiftOfferCard extends StatelessWidget {
  const _ShiftOfferCard({
    required this.item,
    required this.busy,
    required this.onAccept,
  });
  final Json item;
  final bool busy;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) => DjCard(
    margin: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${item['label'] ?? item['trade'] ?? 'Shift'}',
          style: dj(15.5, weight: 750),
        ),
        const SizedBox(height: 4),
        Text(
          '${item['site'] is Json ? (item['site'] as Json)['area'] ?? '' : ''} · ${item['date'] ?? ''} · ${item['start_time'] ?? ''}–${item['end_time'] ?? ''}',
          style: dj(12.5, color: DJ.mute),
        ),
        const SizedBox(height: 8),
        Text(
          '${cedi(((item['net'] as num?) ?? 0) / 100)} take-home',
          style: dj(14, weight: 750, color: DJ.teal),
        ),
        const SizedBox(height: 10),
        DjButton(
          'Take this shift',
          height: 42,
          onPressed: busy ? null : onAccept,
        ),
      ],
    ),
  );
}

class _WorkerShiftCard extends StatelessWidget {
  const _WorkerShiftCard({
    required this.item,
    required this.busy,
    required this.onAction,
  });
  final Json item;
  final bool busy;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final status = '${item['status'] ?? ''}';
    final shift = item['shift'] is Json
        ? item['shift'] as Json
        : const <String, dynamic>{};
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${shift['label'] ?? 'Shift'}',
                  style: dj(15, weight: 750),
                ),
              ),
              Pill(
                status,
                tone: status == 'paid' ? PillTone.teal : PillTone.gold,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${shift['date'] ?? ''} · ${shift['start_time'] ?? ''}–${shift['end_time'] ?? ''}',
            style: dj(12.5, color: DJ.mute),
          ),
          const SizedBox(height: 10),
          if (status == 'accepted')
            Row(
              children: [
                Expanded(
                  child: DjButton(
                    'Check in',
                    height: 42,
                    onPressed: busy ? null : () => onAction('check-in'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DjButton(
                    'Withdraw',
                    height: 42,
                    variant: BtnVariant.secondary,
                    onPressed: busy ? null : () => onAction('withdraw'),
                  ),
                ),
              ],
            )
          else if (status == 'checked_in')
            DjButton(
              'Check out',
              height: 42,
              onPressed: busy ? null : () => onAction('check-out'),
            ),
          if (status == 'disputed')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'You disputed the hours: ${item['dispute_reason'] ?? ''}. D-JOBS will look at it before payment.',
                style: dj(12.5, color: DJ.goldDeep),
              ),
            ),
          if (status == 'approved' &&
              item['approved_minutes'] != null &&
              item['worked_minutes'] != null &&
              item['approved_minutes'] != item['worked_minutes']) ...[
            const SizedBox(height: 8),
            Text(
              'The supervisor changed your hours from ${item['worked_minutes']} to ${item['approved_minutes']} minutes${item['adjust_reason'] != null ? ': ${item['adjust_reason']}' : ''}.',
              style: dj(12.5, color: DJ.mute, height: 1.4),
            ),
            const SizedBox(height: 8),
            DjButton(
              'Disagree with the hours',
              height: 42,
              variant: BtnVariant.secondary,
              onPressed: busy ? null : () => onAction('dispute'),
            ),
          ],
          if ((status == 'approved' || status == 'paid') &&
              item['company_rating'] == null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'Rate ${(shift['company'] as Map?)?['name'] ?? 'the company'}',
                  style: dj(13, weight: 700),
                ),
                const Spacer(),
                Stars(
                  value: 0,
                  size: 26,
                  onChanged: busy ? null : (v) => onAction('rate:$v'),
                ),
              ],
            ),
          ] else if (item['company_rating'] != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text('You rated them ', style: dj(12.5, color: DJ.mute)),
                Stars(value: item['company_rating'] as num, size: 14),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HireProfileForm extends StatefulWidget {
  const _HireProfileForm({required this.profile, required this.types});
  final Json profile;
  final List<Json> types;
  @override
  State<_HireProfileForm> createState() => _HireProfileFormState();
}

class _HireProfileFormState extends State<_HireProfileForm> {
  late final _bio = TextEditingController(
    text: '${widget.profile['bio'] ?? ''}',
  );
  late final Map<String, TextEditingController> _rates = {
    for (final type in widget.types)
      '${type['code']}': TextEditingController(
        text: '${(widget.profile['rates'] as Json?)?['${type['code']}'] ?? ''}',
      ),
  };
  late bool _open = widget.profile['open'] == true;
  late bool _liveIn = widget.profile['live_in'] == true;
  late bool _fullTime = widget.profile['open_to_full_time'] == true;

  @override
  void dispose() {
    _bio.dispose();
    for (final c in _rates.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Your hire profile', style: djDisplay(25)),
      const SizedBox(height: 6),
      Text(
        'Set the monthly rates you offer. The app shows these to customers.',
        style: dj(14, color: DJ.mute, height: 1.4),
      ),
      const SizedBox(height: 12),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Open to household hires'),
        value: _open,
        onChanged: (v) => setState(() => _open = v),
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Live-in work'),
        value: _liveIn,
        onChanged: (v) => setState(() => _liveIn = v),
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Open to licensed full-time roles'),
        value: _fullTime,
        onChanged: (v) => setState(() => _fullTime = v),
      ),
      for (final type in widget.types) ...[
        const SizedBox(height: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${type['label'] ?? type['code']} · monthly rate (GHS)',
              style: dj(12.5, weight: 650, color: DJ.mute),
            ),
            const SizedBox(height: 5),
            DjInput(
              controller: _rates['${type['code']}']!,
              hint: 'Monthly rate in GHS',
              keyboardType: TextInputType.number,
            ),
          ],
        ),
      ],
      const SizedBox(height: 10),
      Text('About you', style: dj(12.5, weight: 650, color: DJ.mute)),
      const SizedBox(height: 5),
      DjInput(
        controller: _bio,
        hint: 'Introduce yourself and your experience',
        maxLines: 3,
      ),
      const SizedBox(height: 16),
      DjButton(
        'Save profile',
        onPressed: () {
          final rates = <String, int>{};
          for (final e in _rates.entries) {
            final value = int.tryParse(e.value.text.trim());
            if (value != null && value > 0) rates[e.key] = value * 100;
          }
          Navigator.pop(context, {
            'open': _open,
            'rates': rates,
            'bio': _bio.text.trim(),
            'live_in': _liveIn,
            'open_to_full_time': _fullTime,
          });
        },
      ),
    ],
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 14),
          DjButton('Try again', onPressed: onRetry),
        ],
      ),
    ),
  );
}

Json _payload(Json response) =>
    response['data'] is Json ? response['data'] as Json : response;

class _DisputeForm extends StatefulWidget {
  const _DisputeForm();
  @override
  State<_DisputeForm> createState() => _DisputeFormState();
}

class _DisputeFormState extends State<_DisputeForm> {
  final _t = TextEditingController();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('What really happened?', style: djDisplay(22)),
      const SizedBox(height: 6),
      Text(
        'Say when you started and finished. D-JOBS checks it with the site before anyone is paid.',
        style: dj(13.5, color: DJ.mute, height: 1.45),
      ),
      const SizedBox(height: 14),
      DjInput(
        controller: _t,
        hint: 'e.g. I worked 7:00 to 17:30, the supervisor left early',
        maxLines: 3,
        minLines: 2,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      DjButton(
        'Send dispute',
        onPressed: _t.text.trim().length > 5
            ? () => Navigator.pop(context, _t.text.trim())
            : null,
      ),
    ],
  );
}
