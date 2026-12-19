import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/data/dummy_data.dart';
import 'package:djobs/customer/screens/request/attachments.dart';
import 'package:djobs/customer/screens/request/nearby_check.dart';
import 'package:djobs/core/data/models.dart' show Address;
import 'package:djobs/core/maps/maps.dart';
import 'package:djobs/core/maps/geo.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:djobs/core/data/rules.dart';
import 'package:djobs/customer/state/auth_store.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/weather/weather_card.dart';
import 'package:djobs/core/widgets/media.dart';
import 'package:djobs/core/widgets/ui.dart';
import 'package:djobs/customer/screens/estimates/estimates_screen.dart';
import 'package:djobs/customer/screens/onboarding/add_address_screen.dart';

class RequestScreen extends StatefulWidget {
  RequestScreen({super.key, this.edit = false});

  /// Change the open request: it is withdrawn and the new one goes out.
  final bool edit;
  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  late final JobStore _store = context.read<JobStore>();
  late final bool _real = context.read<AccountStore>().user != null;
  // Real customers start with an empty box; the demo keeps its sample.
  late final _desc = TextEditingController(
    text: widget.edit
        ? _store.job?.desc ?? ''
        : _store.draftDesc ?? (!_real && _store.draftCategory == 'plumbing' ? 'Kitchen sink is leaking under the cabinet. Water collects every evening.' : ''),
  );
  late String _urgency = widget.edit ? (_store.job?.urgency ?? 'Today') : 'Today';
  late List<DraftMedia> _media = widget.edit ? [..._store.media] : [];
  bool _sending = false;
  /// Where this job is, when it isn't the saved address (current location or a pin).
  Address? _picked;
  int get _photos => _media.where((m) => m.kind == 'photo').length;
  int get _voice => _media.where((m) => m.kind == 'voice').fold(0, (a, m) => a + m.seconds);
  int get _video => _media.where((m) => m.kind == 'video').fold(0, (a, m) => a + m.seconds);
  Timer? _debounce;
  String _matchText = '';

  @override
  void initState() {
    super.initState();
    _matchText = _desc.text;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Saved address, where the phone is now, or a searched / pinned spot.
  Future<void> _chooseLocation() async {
    final saved = context.read<AuthStore>().address;
    final pick = await showDjSheet<String>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Where is the job?', style: djDisplay(22)),
          SizedBox(height: 14),
          if (saved != null)
            _LocOption(Symbols.home_rounded, saved.label, '${saved.line}, ${saved.area}', () => Navigator.pop(ctx, 'saved')),
          _LocOption(Symbols.my_location_rounded, 'My current location', 'Use where this phone is now', () => Navigator.pop(ctx, 'here')),
          _LocOption(Symbols.search_rounded, 'Search or pin on the map', 'Find a place, then drag the pin to the gate', () => Navigator.pop(ctx, 'map')),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'saved':
        setState(() => _picked = null);
      case 'here':
        final bar = ScaffoldMessenger.of(context);
        bar.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, duration: Duration(seconds: 15), content: Text('Finding your exact location…')));
        try {
          final at = await currentSpot(); // waits for an accurate GPS fix
          final s = await Geo.reverse(at);
          if (!mounted) return;
          bar.hideCurrentSnackBar();
          setState(() => _picked = Address(label: 'Current location', line: s?.line.isNotEmpty == true ? s!.line : 'Pinned location', area: s?.area ?? '', lat: at.latitude, lng: at.longitude));
          final acc = lastFix?.accuracy;
          if (acc != null) bar.showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text('Got you, accurate to ±${acc.round()} m. Not quite right? Tap Change → Search or pin on the map.')));
        } catch (e) {
          if (!mounted) return;
          bar.hideCurrentSnackBar();
          final settings = e == preciseOff || '$e'.contains('blocked');
          bar.showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 8),
            content: Text(e is String ? e : 'We couldn’t find your location. Try searching instead.'),
            action: settings ? SnackBarAction(label: 'Settings', onPressed: Geolocator.openAppSettings) : null,
          ));
        }
      case 'map':
        final a = await Navigator.of(context).push<Address>(MaterialPageRoute(builder: (_) => AddAddressScreen(pickOnly: true)));
        if (a != null && mounted) setState(() => _picked = a);
    }
  }

  bool get _ok => _desc.text.trim().length > 5 || _voice > 0 || _video > 0;

  void _onDesc(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: 300), () => setState(() => _matchText = _desc.text));
  }

  Future<void> _submit() async {
    final address = _picked ?? context.read<AuthStore>().address;
    if (widget.edit) {
      setState(() => _sending = true);
      final err = await _store.editAndResend(desc: _desc.text.trim(), urgency: _urgency, media: _media, address: address);
      if (!mounted) return;
      setState(() => _sending = false);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: DJ.red, content: Text(err)));
        return;
      }
      Navigator.of(context).pop();
      return;
    }
    _store.submit(desc: _desc.text.trim(), urgency: _urgency, photos: _photos, voice: _voice, video: _video, address: address, media: _media);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => EstimatesScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final cat = categoryById(context.watch<JobStore>().draftCategory);
    final address = _picked ?? context.watch<AuthStore>().address;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: widget.edit ? 'Edit your request' : 'Tell us about the job', sub: cat.name, onBack: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  DjField(
                    label: 'Show us the problem',
                    helper: 'A short video, a voice note or photos help artisans give an accurate estimate.',
                    child: AttachmentPicker(media: _media, onChanged: (m) => setState(() => _media = m)),
                  ),
                  DjField(
                    label: 'What needs to be done?',
                    helper: 'Example: “Kitchen sink is leaking under the cabinet.”',
                    child: DjInput(
                      controller: _desc,
                      hint: 'Describe the problem in your own words',
                      maxLines: 4,
                      minLines: 3,
                      onChanged: _onDesc,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),
                  MatchPanel(
                    text: _matchText,
                    currentCat: cat.id,
                    onUseCategory: (c) => _store.startDraft(c, desc: _desc.text),
                  ),
                  DjField(
                    label: 'Where is the job?',
                    child: DjCard(
                      padding: EdgeInsets.all(14),
                      onTap: _chooseLocation,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (mapsOn && address?.lat != null && address?.lng != null) ...[
                            IgnorePointer(child: SpotMap(key: ValueKey('${address!.lat},${address.lng}'), at: LatLng(address.lat!, address.lng!), height: 120)),
                            SizedBox(height: 12),
                          ],
                          Row(
                        children: [
                          Icon(address?.label == 'Current location' ? Symbols.my_location_rounded : Symbols.home_pin_rounded, size: 24, color: DJ.teal, fill: 1),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(address?.label ?? 'Add address', style: dj(15, weight: 650)),
                                if (address != null) Text('${address.line}, ${address.area}', style: dj(13, color: DJ.mute)),
                              ],
                            ),
                          ),
                          Text('Change', style: dj(13.5, weight: 700, color: DJ.teal)),
                        ],
                      ),
                        ],
                      ),
                    ),
                  ),
                  DjField(
                    label: 'How urgent is this?',
                    bottom: 0,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final u in ['As soon as possible', 'Today', 'This week', 'Flexible'])
                          DjChip(u, active: _urgency == u, onTap: () => setState(() => _urgency = u)),
                      ],
                    ),
                  ),
                  if (_real && address?.lat != null && address?.lng != null)
                    NearbyCheck(text: _matchText, category: cat.id, lat: address!.lat!, lng: address.lng!),
                  if (address != null && Weather.enabled) ...[
                    SizedBox(height: 18),
                    WeatherCard(address: address, category: cat.id, urgency: _urgency),
                  ],
                ],
              ),
            ),
            FooterBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.edit)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Your request goes out again with these changes. Estimates you already have will be cleared.', textAlign: TextAlign.center, style: dj(12.5, color: DJ.mute, height: 1.4)),
                    ),
                  DjButton(
                    widget.edit ? 'Send the changes' : 'Send to available artisans',
                    icon: widget.edit ? Symbols.restart_alt_rounded : Symbols.campaign_rounded,
                    loading: _sending,
                    onPressed: _ok && !_sending ? _submit : null,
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



/// Simulated recorder: record → stop. Swap for camera/record packages.
class Recorder extends StatefulWidget {
  Recorder({super.key, required this.video, required this.onDone});
  final bool video;
  final ValueChanged<int> onDone;
  @override
  State<Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<Recorder> {
  Timer? _t;
  int _sec = 0;
  bool _rec = false;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _rec = true;
      _sec = 0;
    });
    _t = Timer.periodic(Duration(seconds: 1), (_) => setState(() => _sec++));
  }

  void _stop() {
    _t?.cancel();
    widget.onDone(max(_sec, widget.video ? 14 : 9));
  }

  @override
  Widget build(BuildContext context) {
    if (_rec) {
      return Container(
        height: 112,
        padding: EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: DJ.redSoft, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            PulseDot(color: DJ.red, size: 10),
            SizedBox(width: 4),
            Expanded(
              child: Text('0:${_sec.toString().padLeft(2, '0')}', maxLines: 1, softWrap: false, style: dj(15, weight: 700, color: DJ.red, tabular: true)),
            ),
            Tap(
              onTap: _stop,
              child: Container(
                height: 36,
                padding: EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: DJ.red, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Icon(Symbols.stop_rounded, fill: 1, size: 18, color: DJ.white),
                    SizedBox(width: 4),
                    Text('Stop', style: dj(14, weight: 700, color: DJ.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    final tint = widget.video ? DJ.teal : const Color(0xFF6366F1);
    return Tap(
      onTap: _start,
      child: Container(
        height: 112,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(20), boxShadow: DJ.lift()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: tint.withValues(alpha: .12), shape: BoxShape.circle),
              child: Icon(widget.video ? Symbols.videocam_rounded : Symbols.mic_rounded, size: 22, color: tint, fill: 1),
            ),
            const Spacer(),
            Text(widget.video ? 'Record video' : 'Voice note', style: dj(15, weight: 700)),
            Text(widget.video ? 'Up to 60 seconds' : 'Up to 2 minutes', style: dj(12, color: DJ.mute)),
          ],
        ),
      ),
    );
  }
}

class RecordedClip extends StatefulWidget {
  RecordedClip({super.key, required this.video, required this.seconds, this.onDelete, this.dense = false});
  final bool video, dense;
  final int seconds;
  final VoidCallback? onDelete;
  @override
  State<RecordedClip> createState() => _RecordedClipState();
}

class _RecordedClipState extends State<RecordedClip> {
  bool _playing = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    setState(() => _playing = !_playing);
    _t?.cancel();
    if (_playing) _t = Timer(Duration(milliseconds: 2500), () => setState(() => _playing = false));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(10),
      decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(14), boxShadow: DJ.hairline()),
      child: Row(
        children: [
          if (widget.video)
            SizedBox(
              width: 64,
              height: 48,
              child: StripedBox(radius: 10, dark: true, child: Icon(Symbols.play_arrow_rounded, fill: 1, color: DJ.paper, size: 24)),
            )
          else
            IconBtn(_playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, size: 40, bg: DJ.navy, color: DJ.paper, fill: true, onTap: _toggle),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.video) Waveform(progress: _playing ? .5 : 0),
                if (!widget.video) SizedBox(height: 3),
                Text(
                  '${widget.video ? 'Video walkthrough' : 'Voice note'} · 0:${widget.seconds.toString().padLeft(2, '0')}',
                  style: dj(12.5, weight: 600, color: DJ.mute),
                ),
              ],
            ),
          ),
          if (widget.onDelete != null) IconBtn(Symbols.delete_rounded, size: 36, iconSize: 20, color: DJ.mute, onTap: widget.onDelete),
        ],
      ),
    );
  }
}

class Waveform extends StatelessWidget {
  Waveform({super.key, this.progress = 0, this.bars = 28});
  final double progress;
  final int bars;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < bars; i++)
            AnimatedContainer(
              duration: Duration(milliseconds: 300),
              width: 3,
              height: 4 + (sin(i * 1.7)).abs() * 16,
              margin: EdgeInsets.only(right: 2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < bars * progress ? DJ.gold : DJ.faint),
            ),
        ],
      ),
    );
  }
}

/// "We think you need" live suggestions (spec §6.2).
class MatchPanel extends StatelessWidget {
  MatchPanel({super.key, required this.text, required this.currentCat, required this.onUseCategory});
  final String text, currentCat;
  final ValueChanged<String> onUseCategory;

  @override
  Widget build(BuildContext context) {
    final m = matchJob(text);
    return AnimatedSize(
      duration: Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: 20),
        child: m.skills.isEmpty
            ? Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: DJ.paper,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: DJ.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Symbols.auto_awesome_rounded, size: 18, color: DJ.teal),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Describe the job in your own words and we’ll suggest the right artisans, even if it isn’t one of our usual services.',
                        style: dj(13, color: DJ.mute, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )
            : Container(
                padding: EdgeInsets.all(14),
                decoration: BoxDecoration(color: DJ.tealSoft, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Symbols.auto_awesome_rounded, size: 17, color: DJ.teal),
                        SizedBox(width: 8),
                        Text('WE THINK YOU NEED', style: dj(12, weight: 800, color: DJ.teal, spacing: .08)),
                      ],
                    ),
                    SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < m.skills.length; i++)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: i == 0 ? DJ.navy : DJ.white, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(m.skills[i].name, style: dj(13, weight: 700, color: i == 0 ? DJ.paper : DJ.navy)),
                                if (m.skills[i].pending) ...[
                                  SizedBox(width: 5),
                                  Text('NEW', style: dj(10, weight: 800, color: i == 0 ? DJ.gold : DJ.goldDeep)),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (m.cat != null && m.cat != currentCat)
                      Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Tap(
                          onTap: () => onUseCategory(m.cat!),
                          child: Row(
                            children: [
                              Icon(Symbols.swap_horiz_rounded, size: 17, color: DJ.teal),
                              SizedBox(width: 4),
                              Text('Switch request to ${categoryById(m.cat!).name}', style: dj(13, weight: 700, color: DJ.teal)),
                            ],
                          ),
                        ),
                      ),
                    if (m.pros.isNotEmpty && context.watch<AccountStore>().user == null) ...[
                      SizedBox(height: 14),
                      Text('BEST-MATCHED ARTISANS NEARBY', style: dj(12, weight: 800, color: DJ.teal, spacing: .08)),
                      SizedBox(height: 8),
                      for (final p in m.pros.take(3))
                        Container(
                          margin: EdgeInsets.only(bottom: 8),
                          padding: EdgeInsets.all(10),
                          decoration: BoxDecoration(color: DJ.white, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              PersonAvatar(id: p.artisan.id, initials: p.artisan.initials, tone: p.artisan.tone, size: 36),
                              SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(text: p.artisan.name, style: dj(14, weight: 700)),
                                          TextSpan(
                                            text: ' · ${p.artisan.trade}',
                                            style: dj(12.5, color: DJ.mute),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '★ ${p.artisan.rating} · ${p.overlap.map(skillName).join(', ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: dj(12, color: DJ.mute),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Symbols.verified_rounded, size: 18, fill: 1, color: Color(0xFFB07A12)),
                            ],
                          ),
                        ),
                      Text('Your request goes to these artisans first, then to others with matching skills.', style: dj(12, color: DJ.teal)),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _LocOption extends StatelessWidget {
  const _LocOption(this.icon, this.title, this.sub, this.onTap);
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: DjCard(
      onTap: onTap,
      child: Row(
        children: [
          IconTile(icon, size: 42, bg: DJ.tealSoft, fg: DJ.teal),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: dj(15, weight: 750)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: dj(12.5, color: DJ.mute)),
              ],
            ),
          ),
          Icon(Symbols.chevron_right_rounded, color: DJ.faint),
        ],
      ),
    ),
  );
}
