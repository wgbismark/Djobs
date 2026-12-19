import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/customer/screens/review/tip_card.dart';
import 'package:djobs/core/widgets/ui.dart';

class ReviewScreen extends StatefulWidget {
  ReviewScreen({super.key});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _stars = 5;
  final _tags = {'On time', 'Clean work'};
  bool _done = false, _busy = false;
  String? _err;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final job = store.job;
    if (job == null || job.artisanId == null) return Scaffold();
    final a = artisanById(job.artisanId!);
    final refund = job.paid - job.finalFee - job.fee;

    if (_done) {
      final first = context.read<AuthStore>().user?.first ?? '';
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(26, 60, 26, 20),
                  children: [
                    Center(
                      child: const SuccessMark(size: 170),
                    ),
                    SizedBox(height: 22),
                    Text('Thanks, $first', textAlign: TextAlign.center, style: djDisplay(28, weight: 800, width: 104)),
                    SizedBox(height: 8),
                    Text(
                      'Your review is live and ${ghs(job.finalFee)} has been released to ${a.first}.${refund > 0 ? ' ${ghs(refund)} difference refunded to you.' : ''}',
                      textAlign: TextAlign.center,
                      style: dj(15.5, color: DJ.mute, height: 1.5),
                    ),
                    const SizedBox(height: 26),
                    TipCard(first: a.first),
                  ],
                ),
              ),
              FooterBar(
                hairline: false,
                child: DjButton(
                  'Back to home',
                  onPressed: () {
                    store.archive();
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(22, 0, 22, 24),
                children: [
                  Center(
                    child: PersonAvatar(id: a.id, initials: a.initials, tone: a.tone, size: 72),
                  ),
                  SizedBox(height: 16),
                  Text('How did it go?', textAlign: TextAlign.center, style: djDisplay(28, weight: 800, width: 104)),
                  SizedBox(height: 8),
                  Text(
                    'Your feedback helps other customers book with confidence.',
                    textAlign: TextAlign.center,
                    style: dj(15.5, color: DJ.mute, height: 1.5),
                  ),
                  SizedBox(height: 20),
                  Center(
                    child: Stars(value: _stars, size: 40, onChanged: (v) => setState(() => _stars = v)),
                  ),
                  SizedBox(height: 22),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in ['On time', 'Clean work', 'Fair price', 'Friendly', 'Explained clearly'])
                        DjChip(t, active: _tags.contains(t), onTap: () => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t))),
                    ],
                  ),
                  SizedBox(height: 22),
                  DjInput(hint: 'Tell us about your experience (optional)', maxLines: 4, minLines: 3),
                ],
              ),
            ),
            FooterBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_err != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(_err!, textAlign: TextAlign.center, style: dj(13, color: DJ.red, weight: 650)),
                    ),
                  DjButton(
                    _busy ? 'Confirming…' : (_err != null ? 'Try again' : 'Submit review'),
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _err = null;
                            });
                            final err = await store.confirmAndRate(_stars);
                            if (!mounted) return;
                            setState(() {
                              _busy = false;
                              _err = err;
                              _done = err == null;
                            });
                          },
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
