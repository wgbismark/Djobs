import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/customer/screens/business/shift_screens.dart';
import 'package:djobs/core/data/rules.dart' show cedi;
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

class BusinessHubScreen extends StatefulWidget {
  const BusinessHubScreen({super.key});
  @override
  State<BusinessHubScreen> createState() => _BusinessHubScreenState();
}

class _BusinessHubScreenState extends State<BusinessHubScreen> {
  late Future<Json> _data;
  int _tab = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<Json> _load() async {
    final api = context.read<DjobsApi>();
    final member = _payload(await api.getBusiness());
    final role = member['role'];
    final results = await Future.wait([
      api.listBusinessShifts(),
      api.listFavouriteWorkers(),
      if (role == 'admin') api.listBusinessInvoices() else Future<Json>.value({'data': <Json>[]}),
    ]);
    return {
      'member': member,
      'shifts': (_payload(results[0])['data'] as List? ?? const []).whereType<Json>().toList(),
      'favourites': (_payload(results[1])['data'] as List? ?? const []).whereType<Json>().toList(),
      'invoices': (_payload(results[2])['data'] as List? ?? const []).whereType<Json>().toList(),
    };
  }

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
          TopBar(title: 'Business shifts', onBack: () => Navigator.pop(context)),
          Expanded(
            child: FutureBuilder<Json>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  if (snapshot.error is ApiException && (snapshot.error as ApiException).status == 403) {
                    return _JoinBusiness(busy: _busy, onJoin: _join);
                  }
                  final message = snapshot.error is ApiException ? (snapshot.error as ApiException).message : 'Could not load your business account.';
                  return _ErrorPanel(message: message, onRetry: _refresh);
                }
                if (!snapshot.hasData) return Center(child: Spinner());
                final data = snapshot.data!;
                final member = data['member'] as Json;
                final shifts = data['shifts'] as List<Json>;
                final favourites = data['favourites'] as List<Json>;
                final invoices = data['invoices'] as List<Json>;
                final pending = shifts.fold<int>(0, (n, shift) {
                  final places = (shift['places'] as List? ?? const []).whereType<Json>();
                  return n + places.where((p) => p['status'] == 'submitted').length;
                });
                final labels = ['Shifts', 'Timesheets${pending > 0 ? ' · $pending' : ''}', 'Favourites'];
                if (member['role'] == 'admin') labels.add('Invoices');
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                      child: SlideTabs(labels: labels, index: _tab, onChanged: (i) => setState(() => _tab = i)),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: DjCard(color: DJ.redSoft, child: Text(_error!, style: dj(13, color: DJ.red))),
                      ),
                    Expanded(
                      child: switch (_tab) {
                        0 => _shiftTab(member, shifts),
                        1 => _timesheetsTab(shifts),
                        2 => _favouritesTab(favourites),
                        _ => _invoicesTab(invoices),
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

  Widget _shiftTab(Json member, List<Json> shifts) {
    final company = member['company'] is Json ? member['company'] as Json : const <String, dynamic>{};
    final sites = (member['sites'] as List? ?? const []).whereType<Json>().toList();
    final trades = (member['trades'] as List? ?? const []).whereType<Json>().toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        Reveal(
          child: DjCard(
            color: DJ.brandNavy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${company['name'] ?? 'Your company'}', style: dj(19, weight: 800, color: DJ.cream)),
                const SizedBox(height: 4),
                Text('${member['role'] ?? ''} · ${sites.length} site${sites.length == 1 ? '' : 's'}', style: dj(12.5, color: DJ.cream.withValues(alpha: .8))),
                const SizedBox(height: 12),
                _LightMoneyRow('Booking limit', cedi(((member['booking_limit'] as num?) ?? 0) / 100)),
                _LightMoneyRow('Available credit', cedi((((member['credit_limit'] as num?) ?? 0) - ((member['credit_used'] as num?) ?? 0)) / 100)),
              ],
            ),
          ),
        ),
        SectionLabel('Book workers'),
        if (trades.isEmpty || sites.isEmpty)
          DjCard(child: Text('Ask your company administrator to add at least one site and a trade before booking shifts.', style: dj(13.5, color: DJ.mute, height: 1.45)))
        else
          DjButton('Create shift booking', icon: Symbols.add_rounded, onPressed: _busy ? null : () => _bookShift(member, trades, sites)),
        SectionLabel('Your sites'),
        for (final (i, site) in sites.indexed)
          Reveal(
            index: i,
            child: DjCard(
              margin: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  IconTile(Symbols.location_on_rounded, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${site['name'] ?? 'Site'}', style: dj(14.5, weight: 750)),
                        Text('${site['address'] ?? ''} · ${site['area'] ?? ''}', style: dj(12, color: DJ.mute), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  TextButton(onPressed: () => showDjSheet<void>(context, builder: (_) => SiteCodeSheet(site: '${site['id']}', name: '${site['name'] ?? 'Site'}')), child: const Text('Show code')),
                ],
              ),
            ),
          ),
        SectionLabel('Upcoming & recent shifts'),
        if (shifts.isEmpty) DjCard(child: Text('Shift bookings for your company will appear here.', style: dj(13.5, color: DJ.mute))),
        for (final (i, shift) in shifts.indexed)
          Reveal(
            index: i,
            child: Tap(
              onTap: () async {
                await djPush(context, BusinessShiftScreen(id: '${shift['id']}'));
                if (mounted) _refresh();
              },
              child: _ShiftCard(shift: shift),
            ),
          ),
      ],
    );
  }

  Widget _timesheetsTab(List<Json> shifts) {
    final timesheets = <(Json, Json)>[];
    for (final shift in shifts) {
      for (final place in (shift['places'] as List? ?? const []).whereType<Json>()) {
        timesheets.add((shift, place));
      }
    }
    if (timesheets.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Timesheets appear here when workers check in and out.', textAlign: TextAlign.center, style: dj(14, color: DJ.mute))));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        for (final (i, pair) in timesheets.indexed)
          Reveal(index: i, child: _TimesheetCard(shift: pair.$1, place: pair.$2, busy: _busy, onApprove: () => _approveTimesheet(pair.$2), onRate: (rating) => _rateWorker(pair.$2, rating), onFavourite: () => _favourite(pair.$2))),
      ],
    );
  }

  Widget _favouritesTab(List<Json> favourites) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
    children: [
      if (favourites.isEmpty)
        DjCard(child: Text('Workers you favourite will be offered your shifts first.', style: dj(13.5, color: DJ.mute, height: 1.45))),
      for (final (i, worker) in favourites.indexed)
        Reveal(
          index: i,
          child: DjCard(
            margin: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                IconTile(Symbols.person_rounded, size: 42, bg: DJ.goldSoft, fg: DJ.goldDeep),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${worker['name'] ?? 'Worker'}', style: dj(14.5, weight: 750)), Text('${worker['trade'] ?? worker['registry_id'] ?? ''}', style: dj(12, color: DJ.mute))])),
                TextButton(onPressed: _busy ? null : () => _removeFavourite('${worker['id']}'), child: const Text('Remove')),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _invoicesTab(List<Json> invoices) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
    children: [
      if (invoices.isEmpty) DjCard(child: Text('Monthly company invoices will appear here.', style: dj(13.5, color: DJ.mute))),
      for (final (i, invoice) in invoices.indexed)
        Reveal(
          index: i,
          child: DjCard(
            margin: const EdgeInsets.only(bottom: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [Expanded(child: Text('${invoice['number'] ?? 'Invoice'}', style: dj(15, weight: 750))), Pill('${invoice['status'] ?? ''}', tone: invoice['status'] == 'paid' ? PillTone.teal : PillTone.gold)]),
                const SizedBox(height: 5),
                Text('Month ${invoice['month'] ?? ''} · due ${invoice['due_on'] ?? '—'}', style: dj(12.5, color: DJ.mute)),
                const SizedBox(height: 9),
                MoneyRow('Shift pay', cedi(((invoice['shift_pay'] as num?) ?? 0) / 100)),
                MoneyRow('Fees & plan', cedi((((invoice['shift_fees'] as num?) ?? 0) + ((invoice['plan_fee'] as num?) ?? 0)) / 100)),
                MoneyRow('Total', cedi(((invoice['total'] as num?) ?? 0) / 100), strong: true),
                if (invoice['payment_reference'] != null) Text('Payment reference · ${invoice['payment_reference']}', style: dj(11.5, color: DJ.mute)),
              ],
            ),
          ),
        ),
    ],
  );

  Future<void> _join(String code) async {
    await _run(() async {
      await context.read<DjobsApi>().joinBusiness(code);
    });
  }

  Future<void> _bookShift(Json member, List<Json> trades, List<Json> sites) async {
    final body = await showDjSheet<Json>(context, scroll: true, builder: (_) => _BookingForm(member: member, trades: trades, sites: sites));
    if (body == null || !mounted) return;
    await _run(() async {
      final api = context.read<DjobsApi>();
      final quote = _payload(await api.quoteShift({
        'trade': body['trade'],
        'workers': body['workers'],
        'day_rate': body['day_rate'],
        'start_time': body['start_time'],
        'end_time': body['end_time'],
      }));
      if (!mounted) return;
      final accepted = await showDjSheet<bool>(
        context,
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Confirm shift booking', style: djDisplay(24)),
            const SizedBox(height: 10),
            MoneyRow('Worker pay', cedi(((quote['pay'] as num?) ?? 0) / 100)),
            MoneyRow('D-JOBS fee', cedi(((quote['fee'] as num?) ?? 0) / 100)),
            MoneyRow('Total', cedi(((quote['total'] as num?) ?? 0) / 100), strong: true),
            const SizedBox(height: 6),
            Text('Available credit after booking: ${cedi(((quote['credit_left'] as num?) ?? 0) / 100)}', style: dj(12.5, color: DJ.mute)),
            const SizedBox(height: 16),
            DjButton('Confirm booking', onPressed: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 6),
            DjButton('Go back', variant: BtnVariant.ghost, onPressed: () => Navigator.pop(ctx, false)),
          ],
        ),
      );
      if (accepted == true) {
        await api.bookShift(body, key: ApiClient.newKey());
      }
    });
  }


  Future<void> _approveTimesheet(Json place) async {
    await _run(() async => context.read<DjobsApi>().approveTimesheet('${place['id']}'));
  }

  Future<void> _rateWorker(Json place, int rating) async {
    await _run(() async => context.read<DjobsApi>().rateShiftWorker('${place['id']}', rating));
  }

  Future<void> _favourite(Json place) async {
    final worker = place['worker'] is Json ? place['worker'] as Json : const <String, dynamic>{};
    final id = '${worker['id'] ?? ''}';
    if (id.isEmpty) return;
    await _run(() async => context.read<DjobsApi>().addFavouriteWorker(id));
  }

  Future<void> _removeFavourite(String id) async {
    await _run(() async => context.read<DjobsApi>().removeFavouriteWorker(id));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _refresh();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({required this.member, required this.trades, required this.sites});
  final Json member;
  final List<Json> trades, sites;
  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  late String _trade = '${widget.trades.first['code']}';
  late String _site = '${widget.sites.first['id']}';
  final _workers = TextEditingController(text: '1');
  final _rate = TextEditingController();
  final _start = TextEditingController(text: '07:00');
  final _end = TextEditingController(text: '16:00');
  final _po = TextEditingController();
  final _costCentre = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 1));

  @override
  void dispose() {
    for (final c in [_workers, _rate, _start, _end, _po, _costCentre, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedTrade = widget.trades.firstWhere((t) => t['code'] == _trade, orElse: () => widget.trades.first);
    final minimum = (selectedTrade['minimum_day_rate'] as num?)?.toInt() ?? 0;
    final rate = int.tryParse(_rate.text.trim());
    final valid = (int.tryParse(_workers.text.trim()) ?? 0) > 0 && rate != null && rate * 100 >= minimum;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Book workers', style: djDisplay(25)),
        const SizedBox(height: 6),
        Text('Choose the trade, location, date and day rate. The quote checks your company limits.', style: dj(13.5, color: DJ.mute, height: 1.4)),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _trade,
          decoration: const InputDecoration(labelText: 'Trade'),
          items: [for (final t in widget.trades) DropdownMenuItem(value: '${t['code']}', child: Text('${t['label'] ?? t['code']}'))],
          onChanged: (v) => setState(() => _trade = v ?? _trade),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _site,
          decoration: const InputDecoration(labelText: 'Work site'),
          items: [for (final s in widget.sites) DropdownMenuItem(value: '${s['id']}', child: Text('${s['name']} · ${s['area']}'))],
          onChanged: (v) => setState(() => _site = v ?? _site),
        ),
        const SizedBox(height: 10),
        Tap(
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
            if (picked != null) setState(() => _date = picked);
          },
          child: DjCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(children: [Icon(Symbols.calendar_month_rounded, color: DJ.teal), const SizedBox(width: 9), Text('Date · ${_date.toIso8601String().substring(0, 10)}', style: dj(14, weight: 650))]),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: DjInput(controller: _workers, hint: 'Number of workers', keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: DjInput(controller: _rate, hint: 'Day rate in GHS', keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
        ]),
        const SizedBox(height: 5),
        Text('Minimum ${cedi(minimum / 100)} per worker per day', style: dj(11.5, color: DJ.mute)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: DjInput(controller: _start, hint: '07:00', keyboardType: TextInputType.datetime)),
          const SizedBox(width: 8),
          Expanded(child: DjInput(controller: _end, hint: '16:00', keyboardType: TextInputType.datetime)),
        ]),
        const SizedBox(height: 10),
        DjInput(controller: _po, hint: 'Optional purchase order number'),
        const SizedBox(height: 8),
        DjInput(controller: _costCentre, hint: 'Optional cost centre'),
        const SizedBox(height: 8),
        DjInput(controller: _notes, hint: 'Notes for the workers', maxLines: 2),
        const SizedBox(height: 14),
        DjButton(
          'Get quote',
          onPressed: valid
              ? () => Navigator.pop(context, {
                  'trade': _trade,
                  'workers': int.parse(_workers.text.trim()),
                  'day_rate': int.parse(_rate.text.trim()) * 100,
                  'start_time': _start.text.trim(),
                  'end_time': _end.text.trim(),
                  'site_id': _site,
                  'date': _date.toIso8601String().substring(0, 10),
                  'po_number': _po.text.trim().isEmpty ? null : _po.text.trim(),
                  'cost_centre': _costCentre.text.trim().isEmpty ? null : _costCentre.text.trim(),
                  'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
                })
              : null,
        ),
      ],
    );
  }
}

class _JoinBusiness extends StatefulWidget {
  const _JoinBusiness({required this.onJoin, required this.busy});
  final Future<void> Function(String) onJoin;
  final bool busy;
  @override
  State<_JoinBusiness> createState() => _JoinBusinessState();
}

class _JoinBusinessState extends State<_JoinBusiness> {
  final _code = TextEditingController();
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: DjCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IconTile(Symbols.business_center_rounded, size: 56, radius: 18),
            const SizedBox(height: 14),
            Text('Join your company', textAlign: TextAlign.center, style: djDisplay(24)),
            const SizedBox(height: 7),
            Text('Enter the one-time invitation code from your company administrator to manage shifts and timesheets.', textAlign: TextAlign.center, style: dj(13.5, color: DJ.mute, height: 1.45)),
            const SizedBox(height: 16),
            DjInput(controller: _code, hint: 'Company invitation code', textCapitalization: TextCapitalization.characters, onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            DjButton('Join company', loading: widget.busy, onPressed: _code.text.trim().isEmpty || widget.busy ? null : () => widget.onJoin(_code.text.trim())),
          ],
        ),
      ),
    ),
  );
}

class _LightMoneyRow extends StatelessWidget {
  const _LightMoneyRow(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 7),
    child: Row(children: [Expanded(child: Text(label, style: dj(13, color: DJ.cream.withValues(alpha: .75)))), Text(value, style: dj(13, weight: 750, color: DJ.cream))]),
  );
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.shift});
  final Json shift;
  @override
  Widget build(BuildContext context) => DjCard(
    margin: const EdgeInsets.only(bottom: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [Expanded(child: Text('${shift['label'] ?? shift['trade'] ?? 'Shift'}', style: dj(14.5, weight: 750))), Pill(shift['cancelled'] == true ? 'Cancelled' : '${shift['ref'] ?? 'Booked'}', tone: shift['cancelled'] == true ? PillTone.red : PillTone.teal)]),
        const SizedBox(height: 4),
        Text('${shift['site'] is Json ? (shift['site'] as Json)['name'] ?? '' : ''} · ${shift['date'] ?? ''} · ${shift['start_time'] ?? ''}–${shift['end_time'] ?? ''}', style: dj(12, color: DJ.mute)),
        Text('${shift['places_left'] ?? 0} places left of ${shift['workers'] ?? 0}', style: dj(12, color: DJ.mute)),
      ],
    ),
  );
}

class _TimesheetCard extends StatelessWidget {
  const _TimesheetCard({required this.shift, required this.place, required this.busy, required this.onApprove, required this.onRate, required this.onFavourite});
  final Json shift, place;
  final bool busy;
  final VoidCallback onApprove, onFavourite;
  final ValueChanged<int> onRate;
  @override
  Widget build(BuildContext context) {
    final worker = place['worker'] is Json ? place['worker'] as Json : const <String, dynamic>{};
    final status = '${place['status'] ?? ''}';
    final rating = place['worker_rating'];
    return DjCard(
      margin: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text('${worker['name'] ?? 'Worker'}', style: dj(14.5, weight: 750))), Pill(status, tone: status == 'approved' || status == 'paid' ? PillTone.teal : PillTone.gold)]),
          const SizedBox(height: 4),
          Text('${shift['label'] ?? shift['trade'] ?? 'Shift'} · ${shift['date'] ?? ''}', style: dj(12.5, color: DJ.mute)),
          if (place['worked_minutes'] != null) Text('${(place['worked_minutes'] as num).round()} minutes submitted', style: dj(12, color: DJ.mute)),
          const SizedBox(height: 10),
          if (status == 'submitted')
            DjButton('Approve timesheet', height: 44, onPressed: busy ? null : onApprove)
          else if (status == 'approved' && rating == null)
            Row(
              children: [
                Expanded(child: DjButton('Favourite worker', height: 42, variant: BtnVariant.secondary, onPressed: busy ? null : onFavourite)),
                const SizedBox(width: 8),
                PopupMenuButton<int>(
                  tooltip: 'Rate worker',
                  onSelected: onRate,
                  itemBuilder: (_) => [for (var i = 1; i <= 5; i++) PopupMenuItem(value: i, child: Text('$i star${i == 1 ? '' : 's'}'))],
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(14)), child: Row(children: [Icon(Symbols.star_rounded, color: DJ.goldDeep, size: 18), const SizedBox(width: 5), Text('Rate', style: dj(13, weight: 700, color: DJ.goldDeep))])),
                ),
              ],
            )
          else if (status == 'disputed')
            Text('Disputed: ${place['dispute_reason'] ?? 'Review required'}', style: dj(12.5, color: DJ.red)),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [Text(message, textAlign: TextAlign.center, style: dj(14, color: DJ.mute)), const SizedBox(height: 14), DjButton('Try again', onPressed: onRetry)]),
    ),
  );
}

Json _payload(Json response) => response['data'] is Json ? response['data'] as Json : response;
