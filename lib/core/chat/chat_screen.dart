import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/core/widgets/photo_preview.dart';

/// Chat between a job's customer and its booked artisan. It opens at booking and closes a
/// day after the job ends. New messages come live (message.created) when the live
/// connection is up, and by checking every few seconds when it isn't.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.jobId, required this.me, required this.other, this.jobRef});
  final String jobId;

  /// 'customer' or 'artisan'.
  final String me;

  /// The other person's first name.
  final String other;
  final String? jobRef;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _Msg {
  _Msg(this.j, {this.sending = false});
  Json j;
  bool sending, failed = false;

  /// For a message not sent yet: how to send it again.
  Future<Json> Function()? resend;

  String get id => '${j['id']}';
  String get from => '${j['from']}';
  String get kind => '${j['kind'] ?? 'text'}';
  DateTime get at => DateTime.tryParse('${j['sent_at']}')?.toLocal() ?? DateTime.now();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  late final DjobsApi _api = context.read<DjobsApi>();
  final _msgs = <_Msg>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool? _open;
  bool _loading = true, _busy = false;
  String? _error;
  Timer? _poll;
  StreamSubscription<LiveEvent>? _live;
  int _local = 0;

  // voice notes
  final _rec = AudioRecorder();
  bool _recording = false;
  final _recTime = Stopwatch();
  Timer? _recTick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fetch(initial: true);
    final rt = context.read<Realtime>();
    _live = rt.events.where((e) => e.name == 'message.created' && (e.jobId == null || e.jobId == widget.jobId)).listen((_) => _fetch());
    _schedule();
  }

  /// Live connection up: a slow safety check. Down: every 4 seconds.
  void _schedule() {
    _poll?.cancel();
    final up = context.read<Realtime>().connected;
    _poll = Timer.periodic(Duration(seconds: up ? 30 : 4), (_) => _fetch());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _fetch();
  }

  String? get _lastId {
    for (final m in _msgs.reversed) {
      if (!m.id.startsWith('local')) return m.id;
    }
    return null;
  }

  Future<void> _fetch({bool initial = false, bool all = false}) async {
    try {
      final r = await _api.listMessages(widget.jobId, after: all ? null : _lastId);
      if (!mounted) return;
      final rows = (r['data'] as List? ?? const []).whereType<Json>().toList();
      final open = r['open'] ?? (r['meta'] as Json?)?['open'];
      setState(() {
        _open = open is bool ? open : (_open ?? true);
        _loading = false;
        _error = null;
        if (all) _msgs.removeWhere((m) => !m.id.startsWith('local'));
        for (final j in rows) {
          final i = _msgs.indexWhere((m) => m.id == '${j['id']}');
          i >= 0 ? _msgs[i].j = j : _msgs.add(_Msg(j));
        }
        _msgs.sort((a, b) => a.at.compareTo(b.at));
      });
      if (rows.isNotEmpty || initial) _toEnd();
    } on ApiException catch (e) {
      if (mounted && _msgs.isEmpty) setState(() {
        _loading = false;
        _error = e.status == 404 || e.status == 403 ? 'Chat opens once the job is booked.' : e.message;
      });
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  });

  Future<void> _send(Json preview, Future<Json> Function() call) async {
    final m = _Msg({'id': 'local${_local++}', 'from': widget.me, 'sent_at': DateTime.now().toIso8601String(), ...preview}, sending: true)..resend = call;
    setState(() => _msgs.add(m));
    _toEnd();
    try {
      final r = await call();
      final j = (r['data'] as Json?) ?? r;
      if (!mounted) return;
      setState(() {
        m
          ..j = j
          ..sending = false
          ..resend = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        m
          ..sending = false
          ..failed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)));
    }
  }

  void _sendText() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    setState(() {});
    HapticFeedback.selectionClick();
    _send({'kind': 'text', 'text': t}, () => _api.sendText(widget.jobId, t));
  }

  Future<void> _sendPhoto() async {
    final src = await showDjSheet<ImageSource>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Send a photo', style: djDisplay(22)),
          const SizedBox(height: 14),
          DjButton('Take a photo', icon: Symbols.photo_camera_rounded, onPressed: () => Navigator.pop(ctx, ImageSource.camera)),
          const SizedBox(height: 8),
          DjButton('Choose from gallery', icon: Symbols.photo_library_rounded, variant: BtnVariant.secondary, onPressed: () => Navigator.pop(ctx, ImageSource.gallery)),
        ],
      ),
    );
    if (src == null) return;
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 80);
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    final choice = await previewPhoto(context, bytes, title: 'Send this photo?', use: 'Send', again: src == ImageSource.camera ? 'Take another' : 'Choose another');
    if (!mounted || choice == null) return;
    if (choice == PhotoChoice.again) return _sendPhoto();
    _send({'kind': 'photo', '_bytes': bytes},
 () => _api.sendPhoto(widget.jobId, ApiFile('file', x.name.isEmpty ? 'photo.jpg' : x.name, bytes)));
  }

  Future<void> _startVoice() async {
    if (!await _rec.hasPermission()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Allow the microphone to send voice notes.')));
      return;
    }
    final path = '${Directory.systemTemp.path}/djobs_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000), path: path);
    HapticFeedback.mediumImpact();
    _recTime
      ..reset()
      ..start();
    _recTick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_recTime.elapsed.inSeconds >= 120) _stopVoice(send: true); // the most a note may be
      if (mounted) setState(() {});
    });
    setState(() => _recording = true);
  }

  Future<void> _stopVoice({required bool send}) async {
    _recTick?.cancel();
    _recTime.stop();
    final secs = _recTime.elapsed.inSeconds.clamp(1, 120);
    final path = await _rec.stop();
    if (mounted) setState(() => _recording = false);
    if (!send || path == null) return;
    if (_recTime.elapsed.inMilliseconds < 800) return; // a tap, not a note
    final bytes = await File(path).readAsBytes();
    _send({'kind': 'voice', 'duration_seconds': secs, '_path': path}, () => _api.sendVoice(widget.jobId, ApiFile('file', 'voice.m4a', bytes), secs));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _live?.cancel();
    _recTick?.cancel();
    _rec.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.select<Realtime, bool>((r) => r.connected); // re-plan checks when it changes
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: widget.other, sub: widget.jobRef == null ? 'Chat' : 'Chat · ${widget.jobRef}', onBack: () => Navigator.pop(context)),
            Expanded(
              child: _loading
                  ? Center(child: Spinner())
                  : _error != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(_error!, textAlign: TextAlign.center, style: dj(14.5, color: DJ.mute, height: 1.5))))
                  : RefreshIndicator(
                      color: DJ.teal,
                      onRefresh: () => _fetch(all: true), // fresh photo and voice links too
                      child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        children: [
                          _Notice(other: widget.other),
                          if (_msgs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 40),
                              child: Column(
                                children: [
                                  IconTile(Symbols.forum_rounded, size: 64, radius: 32, iconSize: 30),
                                  const SizedBox(height: 12),
                                  Text('Say hello to ${widget.other}', style: dj(16, weight: 750)),
                                  const SizedBox(height: 4),
                                  Text('Share the gate colour, a landmark or a photo of the problem.', textAlign: TextAlign.center, style: dj(13.5, color: DJ.mute)),
                                ],
                              ),
                            ),
                          for (final (i, m) in _msgs.indexed) ...[
                            if (i == 0 || !DateUtils.isSameDay(_msgs[i - 1].at, m.at)) _DayLabel(m.at),
                            Rise(
                              key: ValueKey(m.id),
                              index: 0,
                              child: _Bubble(
                                m: m,
                                mine: m.from == widget.me,
                                onRetry: m.failed && m.resend != null
                                    ? () {
                                        setState(() => _msgs.remove(m));
                                        _send(Map.of(m.j)..remove('id'), m.resend!);
                                      }
                                    : null,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
            if (_open == false)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                color: DJ.sand,
                child: Text('This chat is closed. It closes a day after the job ends.', textAlign: TextAlign.center, style: dj(13.5, color: DJ.mute)),
              )
            else if (_error == null && !_loading)
              _composer(),
          ],
        ),
      ),
    );
  }

  Widget _composer() {
    final has = _text.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(color: DJ.paper, border: Border(top: BorderSide(color: DJ.line))),
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: calm(context) ? 0 : 220),
        child: _recording
            ? Row(
                key: const ValueKey('rec'),
                children: [
                  IconBtn(Symbols.delete_rounded, color: DJ.red, onTap: () => _stopVoice(send: false)),
                  const SizedBox(width: 6),
                  PulseDot(color: DJ.red, size: 9),
                  const SizedBox(width: 10),
                  Text(_clock(_recTime.elapsed), style: djMono(16, weight: 700)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Recording… up to 2 min', style: dj(13, color: DJ.mute))),
                  IconBtn(Symbols.send_rounded, bg: DJ.teal, color: DJ.paper, fill: true, onTap: () => _stopVoice(send: true)),
                ],
              )
            : Row(
                key: const ValueKey('type'),
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconBtn(Symbols.add_photo_alternate_rounded, color: DJ.teal, onTap: _busy ? null : _sendPhoto),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: DJ.line)),
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        style: dj(15),
                        cursorColor: DJ.teal,
                        decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'Message ${widget.other}', hintStyle: dj(15, color: DJ.faint)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: has
                        ? IconBtn(Symbols.send_rounded, key: const ValueKey('s'), bg: DJ.teal, color: DJ.paper, fill: true, onTap: _sendText)
                        : IconBtn(Symbols.mic_rounded, key: const ValueKey('m'), bg: DJ.tealSoft, color: DJ.teal, fill: true, onTap: _startVoice),
                  ),
                ],
              ),
      ),
    );
  }
}

String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

class _Notice extends StatelessWidget {
  const _Notice({required this.other});
  final String other;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: DJ.goldSoft, borderRadius: BorderRadius.circular(14)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Symbols.shield_rounded, size: 18, fill: 1, color: DJ.goldDeep),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Keep payments in the app: your money is only protected there. Phone numbers are hidden in chat.',
            style: dj(12.5, color: DJ.goldInk, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _DayLabel extends StatelessWidget {
  const _DayLabel(this.d);
  final DateTime d;
  @override
  Widget build(BuildContext context) {
    final today = DateUtils.isSameDay(d, DateTime.now()), yesterday = DateUtils.isSameDay(d, DateTime.now().subtract(const Duration(days: 1)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Text(today ? 'Today' : (yesterday ? 'Yesterday' : DateFormat('EEE d MMM').format(d)), style: dj(12, weight: 700, color: DJ.mute)),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.mine, this.onRetry});
  final _Msg m;
  final bool mine;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final fg = mine ? Colors.white : DJ.navy;
    final bg = mine ? DJ.teal : DJ.white;
    final time = DateFormat('HH:mm').format(m.at);
    final Widget body = switch (m.kind) {
      'photo' => _Photo(url: m.j['file_url'] as String?, bytes: m.j['_bytes'] as List<int>?),
      'voice' => _Voice(url: m.j['file_url'] as String?, path: m.j['_path'] as String?, seconds: (m.j['duration_seconds'] as num?)?.toInt() ?? 0, fg: fg),
      _ => Text('${m.j['text'] ?? ''}', style: dj(15, color: fg, height: 1.4)),
    };
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: m.kind == 'photo' ? const EdgeInsets.all(4) : const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 5),
              bottomRight: Radius.circular(mine ? 5 : 18),
            ),
            border: mine ? null : Border.all(color: DJ.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              body,
              const SizedBox(height: 3),
              Padding(
                padding: m.kind == 'photo' ? const EdgeInsets.fromLTRB(0, 0, 6, 2) : EdgeInsets.zero,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(time, style: dj(10.5, color: mine ? Colors.white.withValues(alpha: .8) : DJ.mute)),
                    if (mine) ...[
                      const SizedBox(width: 4),
                      if (m.sending)
                        Icon(Symbols.schedule_rounded, size: 13, color: Colors.white.withValues(alpha: .8))
                      else if (m.failed)
                        Tap(onTap: onRetry, child: Row(children: [Icon(Symbols.error_rounded, size: 14, color: Colors.white, fill: 1), Text(' Tap to retry', style: dj(10.5, weight: 700, color: Colors.white))]))
                      else
                        Icon(m.j['read_at'] != null ? Symbols.done_all_rounded : Symbols.check_rounded, size: 14, color: m.j['read_at'] != null ? const Color(0xFFB9F6CA) : Colors.white.withValues(alpha: .8)),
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

class _Photo extends StatelessWidget {
  const _Photo({this.url, this.bytes});
  final String? url;
  final List<int>? bytes;
  @override
  Widget build(BuildContext context) {
    final Widget img = bytes != null && bytes!.isNotEmpty
        ? Image.memory(Uint8List.fromList(bytes!), fit: BoxFit.cover)
        : url != null
        ? Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _expired())
        : _expired();
    return Tap(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white), body: Center(child: InteractiveViewer(child: img))))),
      child: ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 220, height: 220, child: img)),
    );
  }

  static Widget _expired() => Container(
    color: const Color(0x22000000),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(12),
    child: const Text('Pull down to reload this photo', textAlign: TextAlign.center),
  );
}

/// A voice note: play/pause with a progress line.
class _Voice extends StatefulWidget {
  const _Voice({this.url, this.path, required this.seconds, required this.fg});
  final String? url, path;
  final int seconds;
  final Color fg;
  @override
  State<_Voice> createState() => _VoiceState();
}

class _VoiceState extends State<_Voice> {
  final _p = AudioPlayer();
  bool _playing = false;
  double _at = 0;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_p.onPositionChanged.listen((d) {
        if (mounted) setState(() => _at = widget.seconds == 0 ? 0 : d.inMilliseconds / (widget.seconds * 1000));
      }))
      ..add(_p.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playing = false;
            _at = 0;
          });
        }
      }));
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _p.pause();
      return setState(() => _playing = false);
    }
    try {
      await _p.play(widget.path != null ? DeviceFileSource(widget.path!) : UrlSource(widget.url ?? ''));
      setState(() => _playing = true);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Pull down to reload, then play again.')));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: Row(
      children: [
        Tap(
          onTap: _toggle,
          child: Icon(_playing ? Symbols.pause_circle_rounded : Symbols.play_circle_rounded, size: 34, fill: 1, color: widget.fg),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: _at.clamp(0.0, 1.0), minHeight: 4, color: widget.fg, backgroundColor: widget.fg.withValues(alpha: .25)),
          ),
        ),
        const SizedBox(width: 8),
        Text(_clock(Duration(seconds: widget.seconds)), style: dj(12, weight: 650, color: widget.fg)),
      ],
    ),
  );
}
