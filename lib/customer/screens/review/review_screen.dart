import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/artisan/widgets/auth_widgets.dart' show ErrorBanner;
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/customer/screens/request/attachments.dart'
    show DraftMedia;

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
  bool _done = false, _busy = false, _addPhotos = false, _mediaFailed = false;
  String? _err, _step;
  List<DraftMedia>? _media;

  String _key(String? id) => 'after:${id ?? 'demo'}';

  /// Uploads the picked photos (if any), then confirms with their ids.
  Future<void> _submit(JobStore store, {bool without = false}) async {
    final job = store.job!;
    final picked = without ? <DraftMedia>[] : [...?_media];
    setState(() {
      _busy = true;
      _err = null;
      _step = null;
    });
    var ids = <String>[];
    if (picked.isNotEmpty && job.serverId != null && store.api != null) {
      try {
        ids = await uploadWorkMedia(
          picked,
          send: apiSender(store.api!),
          onProgress: (d, t) => mounted
              ? setState(
                  () => _step = 'Sending photos: ${d < t ? d + 1 : t} of $t',
                )
              : null,
        );
      } catch (e) {
        if (!mounted) return;
        WorkDrafts.keep(_key(job.serverId), picked);
        return setState(() {
          _busy = false;
          _mediaFailed = true;
          _err = uploadProblem(e);
        });
      }
      if (!mounted) return;
      setState(() => _step = null);
    }
    final err = await store.confirmAndRate(_stars, media: ids);
    if (!mounted) return;
    if (err == null) {
      WorkDrafts.clear(_key(job.serverId));
    } else if (picked.isNotEmpty) {
      if (mediaMissing(err)) {
        for (final m in picked) {
          m.uploadedId = null; // expired on the server: send them again
        }
      }
      WorkDrafts.keep(_key(job.serverId), picked);
    }
    setState(() {
      _busy = false;
      _err = err;
      _mediaFailed = err != null && picked.isNotEmpty;
      _done = err == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<JobStore>();
    final job = store.job;
    if (job == null || job.artisanId == null) return Scaffold();
    final a = artisanById(job.artisanId!);
    final refund = job.paid - job.finalFee - job.fee;
    final media = _media ??= WorkDrafts.of(_key(job.serverId));
    final workDone = mediaOf(job.media, MediaStage.workDone);
    final room = workRoom(mediaOf(job.media, MediaStage.after));
    final canPhoto = room.photos > 0 || room.videos > 0;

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
                    Center(child: const SuccessMark(size: 170)),
                    SizedBox(height: 22),
                    Text(
                      'Thanks, $first',
                      textAlign: TextAlign.center,
                      style: djDisplay(28, weight: 800, width: 104),
                    ),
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

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              TopBar(onBack: _busy ? null : () => Navigator.pop(context)),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(22, 0, 22, 24),
                  children: [
                    Center(
                      child: PersonAvatar(
                        id: a.id,
                        initials: a.initials,
                        tone: a.tone,
                        size: 72,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'How did it go?',
                      textAlign: TextAlign.center,
                      style: djDisplay(28, weight: 800, width: 104),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Your feedback helps other customers book with confidence.',
                      textAlign: TextAlign.center,
                      style: dj(15.5, color: DJ.mute, height: 1.5),
                    ),
                    SizedBox(height: 20),
                    Center(
                      child: Stars(
                        value: _stars,
                        size: 40,
                        onChanged: (v) => setState(() => _stars = v),
                      ),
                    ),
                    SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in [
                          'On time',
                          'Clean work',
                          'Fair price',
                          'Friendly',
                          'Explained clearly',
                        ])
                          DjChip(
                            t,
                            active: _tags.contains(t),
                            onTap: () => setState(
                              () => _tags.contains(t)
                                  ? _tags.remove(t)
                                  : _tags.add(t),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 22),
                    DjInput(
                      hint: 'Tell us about your experience (optional)',
                      maxLines: 4,
                      minLines: 3,
                    ),
                    if (workDone.any((m) => m['url'] != null)) ...[
                      SizedBox(height: 22),
                      StagedJobMedia(
                        media: workDone,
                        stages: const [MediaStage.workDone],
                        who: {MediaStage.workDone: 'by ${a.first}'},
                      ),
                    ],
                    if (canPhoto) ...[
                      SizedBox(height: 18),
                      AnimatedSize(
                        duration: Duration(
                          milliseconds: calm(context) ? 0 : 300,
                        ),
                        curve: DJ.sheetCurve,
                        alignment: Alignment.topCenter,
                        child: _addPhotos || media.isNotEmpty
                            ? DjCard(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Your photos of the finished work',
                                      style: dj(15, weight: 750),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Optional. Only you, ${a.first} and D-JOBS staff can see them.',
                                      style: dj(
                                        13,
                                        color: DJ.mute,
                                        height: 1.4,
                                      ),
                                    ),
                                    SizedBox(height: 12),
                                    WorkMediaPicker(
                                      media: media,
                                      enabled: !_busy,
                                      photoRoom: room.photos,
                                      videoRoom: room.videos,
                                      onChanged: (m) {
                                        setState(() {
                                          _media = m;
                                          if (m.isEmpty) _mediaFailed = false;
                                        });
                                        WorkDrafts.keep(_key(job.serverId), m);
                                      },
                                    ),
                                  ],
                                ),
                              )
                            : DjButton(
                                'Add photos (optional)',
                                variant: BtnVariant.secondary,
                                height: 48,
                                icon: Symbols.add_a_photo_rounded,
                                onPressed: _busy
                                    ? null
                                    : () => setState(() => _addPhotos = true),
                              ),
                      ),
                    ],
                    if (_err != null) ...[
                      SizedBox(height: 18),
                      ErrorBanner(_err!),
                    ],
                  ],
                ),
              ),
              FooterBar(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DjButton(
                      _busy
                          ? (_step ?? 'Confirming…')
                          : (_err != null
                                ? 'Try again'
                                : (media.isEmpty
                                      ? 'Submit review'
                                      : 'Submit review with ${media.length} picture${media.length == 1 ? '' : 's'}')),
                      loading: _busy,
                      onPressed: _busy ? null : () => _submit(store),
                    ),
                    if (_mediaFailed && !_busy && media.isNotEmpty) ...[
                      SizedBox(height: 8),
                      DjButton(
                        'Submit without photos',
                        variant: BtnVariant.ghost,
                        height: 46,
                        onPressed: () => _submit(store, without: true),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
