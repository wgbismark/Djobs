import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/hires/hire_detail_screen.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/core/auth/face_check_screen.dart';

class HiresScreen extends StatefulWidget {
  const HiresScreen({super.key});
  @override
  State<HiresScreen> createState() => _HiresScreenState();
}

class _HiresScreenState extends State<HiresScreen> {
  late Future<List<Json>> _data;
  Future<Json>? _workers;
  int _tab = 0;
  String _type = 'househelp';
  bool _liveIn = false;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<List<Json>> _load() async {
    final api = context.read<DjobsApi>();
    final result = await Future.wait([api.getHireOptions(), api.listHires()]);
    final options = _payload(result[0]);
    final types = (options['types'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    if (types.isNotEmpty && !types.any((t) => t['code'] == _type))
      _type = '${types.first['code']}';
    _workers = api.searchHireWorkers(_type, liveIn: _liveIn);
    return result;
  }

  Future<void> _refresh() async {
    setState(() {
      _error = null;
      _data = _load();
    });
    await _data;
  }

  void _searchWorkers() {
    setState(
      () => _workers = context.read<DjobsApi>().searchHireWorkers(
        _type,
        liveIn: _liveIn,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(title: 'Hire a worker', sub: 'Reliable help, agreed directly'),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final message = snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load hire options.';
                  return _ErrorPanel(message: message, onRetry: _refresh);
                }
                if (!snapshot.hasData) return Center(child: Spinner());
                final options = _payload(snapshot.data![0]);
                final hireList =
                    (_payload(snapshot.data![1])['data'] as List? ?? const [])
                        .whereType<Json>()
                        .toList();
                final types = (options['types'] as List? ?? const [])
                    .whereType<Json>()
                    .toList();
                final count = hireList
                    .where((h) => !['ended', 'cancelled'].contains(h['status']))
                    .length;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
                      child: SlideTabs(
                        labels: [
                          'Find a worker',
                          'My hires${count > 0 ? ' · $count' : ''}',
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
                      child: _tab == 0
                          ? _findWorkers(types)
                          : _myHires(hireList),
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

  Widget _findWorkers(List<Json> types) {
    final selected = types.where((t) => t['code'] == _type).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        Reveal(
          child: DjCard(
            color: DJ.brandNavy,
            child: Row(
              children: [
                Icon(Symbols.home_work_rounded, color: DJ.gold, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Work on your terms',
                        style: dj(18, weight: 800, color: DJ.cream),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Choose the work, schedule and pay period that suit your home.',
                        style: dj(
                          13,
                          color: DJ.cream.withValues(alpha: .8),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SectionLabel('What kind of help?'),
        DropdownButtonFormField<String>(
          initialValue: types.any((t) => t['code'] == _type)
              ? _type
              : (types.firstOrNull?['code'] as String?),
          decoration: const InputDecoration(labelText: 'Type of work'),
          items: [
            for (final item in types)
              DropdownMenuItem(
                value: '${item['code']}',
                child: Text('${item['label'] ?? item['code']}'),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _type = v);
            _searchWorkers();
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          contentPadding: const EdgeInsets.symmetric(horizontal: 2),
          title: Text('Live-in work', style: dj(14, weight: 650)),
          value: _liveIn,
          onChanged: (v) {
            setState(() => _liveIn = v);
            _searchWorkers();
          },
        ),
        if (selected != null && selected['background_check'] == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(Symbols.shield_rounded, size: 17, color: DJ.teal),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'This role requires a completed background check.',
                    style: dj(12.5, color: DJ.mute),
                  ),
                ),
              ],
            ),
          ),
        SectionLabel('Available workers'),
        FutureBuilder<Json>(
          future: _workers,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _InlineError(
                message: snapshot.error is ApiException
                    ? (snapshot.error as ApiException).message
                    : 'Could not find workers.',
                onRetry: _searchWorkers,
              );
            }
            if (!snapshot.hasData)
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Spinner()),
              );
            final workers =
                (_payload(snapshot.data!)['data'] as List? ?? const [])
                    .whereType<Json>()
                    .toList();
            if (workers.isEmpty)
              return DjCard(
                child: Text(
                  'No workers are open to this type of hire right now. Try another category or check again later.',
                  style: dj(14, color: DJ.mute, height: 1.5),
                ),
              );
            return Column(
              children: [
                for (final (i, worker) in workers.indexed)
                  Reveal(
                    index: i,
                    child: _WorkerCard(
                      worker: worker,
                      onOffer: _busy ? null : () => _offer(worker),
                    ),
                  ),
              ],
            );
          },
        ),
        if (selected != null) ...[
          const SizedBox(height: 10),
          Text(
            'Usual monthly rate ${cedi(((selected['monthly_rate'] as num?) ?? 0) / 100)} · ${selected['days'] ?? 5} days a week. You and the worker agree the final terms before payment.',
            style: dj(12.5, color: DJ.mute, height: 1.45),
          ),
        ],
      ],
    );
  }

  Widget _myHires(List<Json> hires) {
    if (hires.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTile(
                Symbols.event_busy_rounded,
                size: 60,
                radius: 30,
                bg: DJ.sand,
                fg: DJ.mute,
              ),
              const SizedBox(height: 14),
              Text('No hires yet', style: dj(18, weight: 800)),
              const SizedBox(height: 5),
              Text(
                'When you send a worker an offer, you can follow it here.',
                textAlign: TextAlign.center,
                style: dj(14, color: DJ.mute),
              ),
              const SizedBox(height: 18),
              DjButton(
                'Find a worker',
                expand: false,
                onPressed: () => setState(() => _tab = 0),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        SectionLabel('Your hires'),
        for (final (i, hire) in hires.indexed)
          Reveal(
            index: i,
            child: _HireCard(hire: hire, onTap: () => _showHire(hire)),
          ),
      ],
    );
  }

  Future<void> _offer(Json worker) async {
    final address = context.read<AuthStore>().address;
    final result = await showDjSheet<Json>(
      context,
      scroll: true,
      builder: (ctx) => _OfferForm(
        worker: worker,
        type: _type,
        liveIn: _liveIn,
        initialAddress: address?.line ?? '',
        initialArea: address?.area ?? '',
        lat: address?.lat,
        lng: address?.lng,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<DjobsApi>().offerHire(result, key: ApiClient.newKey());
      await _refresh();
      if (mounted) {
        setState(() => _tab = 1);
        _notice('Offer sent', 'The worker can accept or decline your offer.');
      }
    } on ApiException catch (e) {
      if (mounted) {
        if (await handleFaceCheckError(context, e)) {
          await _offer(worker);
          return;
        }
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showHire(Json row) async {
    final hire = '${row['id'] ?? ''}';
    if (hire.isEmpty) return;
    await djPush(context, HireDetailScreen(id: hire, worker: false));
    if (mounted) await _refresh();
  }

  void _notice(String title, String body) {
    showDjSheet<void>(
      context,
      builder: (ctx) => Column(
        children: [
          const SuccessMark(size: 112),
          Text(title, style: djDisplay(24)),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: dj(14, color: DJ.mute),
          ),
          const SizedBox(height: 18),
          DjButton('Done', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard({required this.worker, required this.onOffer});
  final Json worker;
  final VoidCallback? onOffer;

  @override
  Widget build(BuildContext context) {
    final rating = (worker['hire_rating'] as num?)?.toStringAsFixed(1);
    final name = '${worker['name'] ?? 'Verified worker'}';
    return DjCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(
                id: '${worker['id'] ?? name}',
                initials: _initials(name),
                tone: DJ.teal,
                size: 46,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: dj(15.5, weight: 750),
                    ),
                    Text(
                      '${worker['type'] ?? worker['registry_id'] ?? 'Verified D-JOBS worker'}',
                      style: dj(12.5, color: DJ.mute),
                    ),
                  ],
                ),
              ),
              if (rating != null)
                Row(
                  children: [
                    Icon(
                      Symbols.star_rounded,
                      size: 16,
                      color: DJ.goldDeep,
                      fill: 1,
                    ),
                    const SizedBox(width: 3),
                    Text(rating, style: dj(13, weight: 700)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 7,
            children: [
              _Tag(
                '${worker['years_experience'] ?? 0} years experience',
                Symbols.workspace_premium_rounded,
              ),
              if (worker['live_in'] == true)
                _Tag('Live-in', Symbols.night_shelter_rounded),
              if (worker['background_checked'] == true)
                _Tag('Background checked', Symbols.verified_user_rounded),
            ],
          ),
          const SizedBox(height: 10),
          if ('${worker['bio'] ?? ''}'.isNotEmpty)
            Text(
              '${worker['bio']}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: dj(13, color: DJ.mute, height: 1.4),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${cedi(((worker['monthly_rate'] as num?) ?? 0) / 100)} / month',
                  style: dj(15, weight: 800, color: DJ.teal),
                ),
              ),
              DjButton(
                'Offer hire',
                height: 42,
                expand: false,
                onPressed: onOffer,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OfferForm extends StatefulWidget {
  const _OfferForm({
    required this.worker,
    required this.type,
    required this.liveIn,
    required this.initialAddress,
    required this.initialArea,
    required this.lat,
    required this.lng,
  });
  final Json worker;
  final String type, initialAddress, initialArea;
  final bool liveIn;
  final double? lat, lng;

  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  late final _address = TextEditingController(text: widget.initialAddress);
  late final _area = TextEditingController(text: widget.initialArea);
  final _duties = TextEditingController();
  final _start = TextEditingController(text: '07:00');
  final _end = TextEditingController(text: '16:00');
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  String _payEvery = 'week';
  final Set<int> _weekdays = {1, 2, 3, 4, 5};

  @override
  void dispose() {
    _address.dispose();
    _area.dispose();
    _duties.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  bool get _valid =>
      _address.text.trim().length >= 5 &&
      _area.text.trim().isNotEmpty &&
      _duties.text.trim().length >= 5 &&
      _weekdays.isNotEmpty &&
      widget.lat != null &&
      widget.lng != null;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Offer a hire', style: djDisplay(26)),
      const SizedBox(height: 5),
      Text(
        'Set the schedule and location. The worker’s rate is used.',
        style: dj(14, color: DJ.mute, height: 1.4),
      ),
      const SizedBox(height: 16),
      DjCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            PersonAvatar(
              id: '${widget.worker['id']}',
              initials: _initials('${widget.worker['name'] ?? 'Worker'}'),
              tone: DJ.teal,
              size: 42,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${widget.worker['name'] ?? 'Worker'}',
                style: dj(15, weight: 750),
              ),
            ),
            Text(
              '${cedi(((widget.worker['monthly_rate'] as num?) ?? 0) / 100)}/mo',
              style: dj(12.5, weight: 700, color: DJ.teal),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Tap(
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: _date,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 365)),
          );
          if (d != null) setState(() => _date = d);
        },
        child: DjCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(Symbols.calendar_month_rounded, color: DJ.teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Starts ${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
                  style: dj(14, weight: 650),
                ),
              ),
              Icon(Symbols.chevron_right_rounded, color: DJ.faint),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text('Days each week', style: dj(13, weight: 700)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        children: [
          for (final (day, label) in const [
            (1, 'M'),
            (2, 'T'),
            (3, 'W'),
            (4, 'T'),
            (5, 'F'),
            (6, 'S'),
            (7, 'S'),
          ])
            DjChip(
              label,
              active: _weekdays.contains(day),
              onTap: () => setState(() {
                if (_weekdays.contains(day)) {
                  _weekdays.remove(day);
                } else if (_weekdays.length < 6) {
                  _weekdays.add(day);
                }
              }),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start time',
                  style: dj(12.5, weight: 650, color: DJ.mute),
                ),
                const SizedBox(height: 5),
                DjInput(
                  controller: _start,
                  hint: '07:00',
                  keyboardType: TextInputType.datetime,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('End time', style: dj(12.5, weight: 650, color: DJ.mute)),
                const SizedBox(height: 5),
                DjInput(
                  controller: _end,
                  hint: '16:00',
                  keyboardType: TextInputType.datetime,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: _payEvery,
        decoration: const InputDecoration(labelText: 'Pay period'),
        items: const [
          DropdownMenuItem(value: 'week', child: Text('Weekly')),
          DropdownMenuItem(value: 'month', child: Text('Monthly')),
        ],
        onChanged: (v) => setState(() => _payEvery = v ?? 'week'),
      ),
      const SizedBox(height: 10),
      Text('Work address', style: dj(12.5, weight: 650, color: DJ.mute)),
      const SizedBox(height: 5),
      DjInput(
        controller: _address,
        hint: 'Street address',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Text('Area', style: dj(12.5, weight: 650, color: DJ.mute)),
      const SizedBox(height: 5),
      DjInput(
        controller: _area,
        hint: 'Neighbourhood',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Text('Duties', style: dj(12.5, weight: 650, color: DJ.mute)),
      const SizedBox(height: 5),
      DjInput(
        controller: _duties,
        hint: 'Describe the work and expectations',
        maxLines: 3,
        onChanged: (_) => setState(() {}),
      ),
      if (widget.lat == null || widget.lng == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Add a saved address with a map pin before sending an offer.',
            style: dj(12.5, color: DJ.goldDeep),
          ),
        ),
      const SizedBox(height: 16),
      DjButton(
        'Send offer',
        icon: Symbols.send_rounded,
        onPressed: _valid
            ? () => Navigator.pop(context, {
                'artisan_id': widget.worker['id'],
                'type': widget.type,
                'starts_on': _date.toIso8601String().substring(0, 10),
                'weekdays': _weekdays.toList()..sort(),
                'start_time': _start.text.trim(),
                'end_time': _end.text.trim(),
                'pay_every': _payEvery,
                'address': _address.text.trim(),
                'area': _area.text.trim(),
                'location': {'lat': widget.lat, 'lng': widget.lng},
                'duties': _duties.text.trim(),
                'live_in': widget.liveIn,
              })
            : null,
      ),
    ],
  );
}

class _HireCard extends StatelessWidget {
  const _HireCard({required this.hire, required this.onTap});
  final Json hire;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DjCard(
    margin: const EdgeInsets.only(bottom: 10),
    onTap: onTap,
    child: Row(
      children: [
        IconTile(Symbols.home_work_rounded, size: 44, radius: 22),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${hire['label'] ?? hire['type'] ?? 'Hire'} · ${hire['area'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: dj(14.5, weight: 750),
              ),
              const SizedBox(height: 4),
              Text(
                '${hire['status'] ?? ''} · ${hire['ref'] ?? ''}',
                style: dj(12, color: DJ.mute),
              ),
            ],
          ),
        ),
        Icon(Symbols.chevron_right_rounded, color: DJ.faint),
      ],
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.icon);
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: DJ.sand,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: DJ.teal),
        const SizedBox(width: 4),
        Text(label, style: dj(11.5, weight: 650, color: DJ.navy)),
      ],
    ),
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

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => DjCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: dj(13.5, color: DJ.red)),
        const SizedBox(height: 10),
        DjButton(
          'Retry',
          height: 42,
          variant: BtnVariant.secondary,
          onPressed: onRetry,
        ),
      ],
    ),
  );
}

Json _payload(Json response) =>
    response['data'] is Json ? response['data'] as Json : response;

String _initials(String value) => value
    .trim()
    .split(RegExp(r'\s+'))
    .take(2)
    .map((part) => part.isNotEmpty ? part[0].toUpperCase() : '')
    .join();
