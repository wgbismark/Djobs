import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart';

/// "Why am I not seeing jobs?": asks the server what it knows about this artisan
/// and what the job feed returns, so a missing job can be traced to the app or the backend.
Future<void> showFeedCheck(BuildContext context) => showDjSheet<void>(context, scroll: true, builder: (_) => const _FeedCheck());

class _FeedCheck extends StatefulWidget {
  const _FeedCheck();
  @override
  State<_FeedCheck> createState() => _FeedCheckState();
}

class _Row {
  _Row(this.label, this.value, {this.bad = false});
  final String label, value;
  final bool bad;
}

class _FeedCheckState extends State<_FeedCheck> {
  List<_Row>? rows;
  String report = '';

  @override
  void initState() {
    super.initState();
    _run();
  }

  static String _list(Object? v) {
    if (v is List) {
      return v.isEmpty ? '(none)' : v.map((e) => e is Map ? (e['name'] ?? e['code'] ?? e['id']) : e).join(', ');
    }
    if (v is Map) return '${v['name'] ?? v['code'] ?? v}';
    return v == null || '$v'.isEmpty ? '(missing)' : '$v';
  }

  Future<void> _run() async {
    final api = context.read<DjobsApi>();
    final work = context.read<WorkStore>();
    final out = <_Row>[];
    String? trade;
    var skillText = '';
    final log = <String, Object?>{};
    try {
      final p = ((await api.getMyArtisanProfile())['artisan'] as Json?) ?? {};
      trade = ((p['categories'] as List?)?.firstOrNull)?.toString();
      skillText = [for (final k in (p['skills'] as List? ?? const [])) k is Map ? '${k['name']} (${k['status']})' : '$k'].join(', ');
      out.add(_Row('Skills', skillText.isEmpty ? '(none)' : skillText, bad: skillText.isEmpty));
      log['artisan'] = {for (final k in ['id', 'reg_id', 'status', 'kyc_status', 'categories', 'district', 'work_areas', 'years_experience']) k: p[k]};
      out
        ..add(_Row('Status', _list(p['status']), bad: p['status'] != 'active'))
        ..add(_Row('Services', _list(p['categories']), bad: (p['categories'] as List?)?.isEmpty ?? true))
        ..add(_Row('District', _list(p['district']), bad: p['district'] == null))
        ..add(_Row('Work areas', _list(p['work_areas'])));
    } on ApiException catch (e) {
      out.add(_Row('Artisan profile', 'Error ${e.status}: ${e.message}', bad: true));
      log['artisan_error'] = '${e.status} ${e.message}';
    }
    try {
      final at = await artisanSpot();
      out.add(_Row('Phone location', '${at.latitude.toStringAsFixed(4)}, ${at.longitude.toStringAsFixed(4)}'));
      log['location'] = [at.latitude, at.longitude];
      final pr = await api.setPresence(true, location: {'lat': at.latitude, 'lng': at.longitude});
      out.add(_Row('Online on server', 'Yes · server says ${pr['new_jobs'] ?? '?'} new job(s)', bad: (pr['new_jobs'] ?? 0) == 0));
      if (trade != null) {
        try {
          final m = await api.suggestMatch(skillText.isEmpty ? 'I need a $trade' : 'I need help with ${skillText.replaceAll(RegExp(r' \(\w+\)'), '')}', category: trade, location: {'lat': at.latitude, 'lng': at.longitude});
          out.add(_Row('Server counts $trade artisans here', '${m['artisans_nearby'] ?? '?'}', bad: (m['artisans_nearby'] ?? 0) == 0));
          log['match_here'] = m;
        } on ApiException catch (e) {
          log['match_error'] = '${e.status} ${e.message}';
        }
      }
      log['presence_response'] = pr;
    } catch (e) {
      out.add(_Row('Online on server', e is ApiException ? 'Error ${e.status}: ${e.message}' : 'No GPS: $e', bad: true));
      log['presence_error'] = '$e';
    }
    try {
      final r = await api.listArtisanJobs('new');
      final rows = (r['data'] as List? ?? const []).whereType<Json>().toList();
      out.add(_Row('Open jobs the server sends', '${rows.length}', bad: rows.isEmpty));
      for (final j in rows.take(5)) {
        out.add(_Row('  ${j['ref'] ?? j['id']}', '${j['category'] ?? ''} · ${j['status'] ?? ''}'));
      }
      log['jobs_new'] = {'count': rows.length, 'refs': rows.map((j) => j['ref'] ?? j['id']).toList(), 'meta': r['meta']};
    } on ApiException catch (e) {
      out.add(_Row('Open jobs', 'Error ${e.status}: ${e.message}', bad: true));
      log['jobs_error'] = '${e.status} ${e.message}';
    }
    for (final v in ['sent', 'active']) {
      try {
        final rows = ((await api.listArtisanJobs(v))['data'] as List? ?? const []).whereType<Json>().toList();
        final n = rows.length;
        out.add(_Row(v == 'sent' ? 'Estimates I sent' : 'Active jobs', [
          '$n',
          for (final j in rows) '${j['ref']} · ${j['category']} · ${j['status']}${j['my_estimate'] is Map ? ' · ₵${((j['my_estimate'] as Map)['amount'] as num? ?? 0) ~/ 100} ${(j['my_estimate'] as Map)['status']}' : ''}',
        ].join('\n')));
        log['jobs_$v'] = n;
      } on ApiException catch (_) {}
    }
    log['app_feed_count'] = work.feed.length;
    if (!mounted) return;
    setState(() {
      rows = out;
      report = 'D-JOBS artisan feed check ${DateTime.now().toIso8601String()}\nGET /artisans/me, POST /artisan/presence, GET /artisan/jobs?view=new\n${const JsonEncoder.withIndent('  ').convert(log)}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Why am I not seeing jobs?', style: djDisplay(22)),
        const SizedBox(height: 6),
        Text('What the D-JOBS server says about your account right now. A job only reaches you when its service is one of yours and it is in your area.', style: dj(13.5, color: DJ.mute, height: 1.45)),
        const SizedBox(height: 16),
        if (r == null)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else ...[
          for (final x in r)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(x.bad ? Symbols.error_rounded : Symbols.check_circle_rounded, size: 18, fill: 1, color: x.bad ? DJ.red : DJ.teal),
                  const SizedBox(width: 10),
                  Expanded(flex: 4, child: Text(x.label, style: dj(13.5, color: DJ.mute))),
                  Expanded(flex: 6, child: Text(x.value, style: dj(13.5, weight: 700))),
                ],
              ),
            ),
          const SizedBox(height: 16),
          DjButton(
            'Copy report for D-JOBS',
            icon: Symbols.content_copy_rounded,
            variant: BtnVariant.secondary,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: report));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Report copied')));
            },
          ),
          const SizedBox(height: 8),
          DjButton('Check again', variant: BtnVariant.ghost, onPressed: () {
            setState(() => rows = null);
            _run();
          }),
        ],
      ],
    );
  }
}
