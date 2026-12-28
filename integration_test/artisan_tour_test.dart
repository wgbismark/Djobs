import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:djobs/app.dart';
import 'package:djobs/artisan/app.dart' show navigatorKey;
import 'package:djobs/artisan/screens/jobs/post_detail_screen.dart' show PostCard;
import 'package:djobs/artisan/state/session_store.dart';
import 'package:djobs/artisan/state/work_store.dart';
import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/ui.dart' show PersonAvatar;
import 'package:djobs/core/widgets/work_media.dart';
import 'package:djobs/customer/screens/request/attachments.dart' show DraftMedia;
import 'package:djobs/providers.dart';

import 'tour_script.dart';

/// The recorded artisan how-to. Runs on a phone with made-up data and a fake server
/// on the phone itself: nothing reaches D-JOBS. TOUR_MS = each line's voice length.
final _caption = ValueNotifier<int?>(null);
final _dot = ValueNotifier<Offset?>(null);
bool _approved = false;

http.Response _json(Object b, [int s = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json'});

DjobsApi _fakeServer() => DjobsApi(
  ApiClient(
    MemoryTokenStore(),
    client: MockClient((r) async {
      final p = r.url.path;
      if (p.endsWith('/artisans/registration-options')) {
        return _json({
          'terms_version': '1',
          'regions': [
            {'code': 'GA', 'name': 'Greater Accra'},
          ],
          'districts': [
            {'code': 'GA-ADT', 'name': 'Adentan', 'region': 'GA'},
            {'code': 'GA-LEK', 'name': 'La Nkwantanang Madina', 'region': 'GA'},
          ],
          'trades': [
            for (final (code, name, skills) in [
              ('plumbing', 'Plumbing', ['Leak detection & repair', 'Pipe installation', 'Water tank cleaning', 'Toilet & cistern repair', 'Drain unblocking']),
              ('electrical', 'Electrical', ['House wiring', 'Socket & switch repair', 'Solar installation']),
              ('tiling', 'Tiling & masonry', ['Floor tiling', 'Block laying']),
            ])
              {
                'code': code,
                'name': name,
                'skills': [
                  for (final (i, s) in skills.indexed) {'code': '$code$i', 'name': s, 'popular': i < 3, 'keywords': []},
                ],
              },
          ],
        });
      }
      if (p.endsWith('/artisans/me') && r.method == 'GET') {
        return _json({
          'artisan': {
            'name': 'Kwame Mensah',
            'status': _approved ? 'active' : 'pending',
            'kyc_status': _approved ? 'approved' : 'submitted',
            'registration': _approved
                ? {'state': 'approved', 'title': 'You’re approved', 'message': 'You can receive jobs.', 'next_step': 'none'}
                : {
                    'state': 'submitted',
                    'title': 'We’re checking your registration',
                    'message': 'Your partner manager and D-JOBS are checking your details. We’ll send you an SMS when it’s done.',
                    'next_step': 'wait',
                  },
          },
        });
      }
      return _json({'title': 'Not found', 'detail': 'Not found'}, 404);
    }),
  ),
);

/// The captions and the finger marker, above every screen.
class _TourFrame extends StatelessWidget {
  const _TourFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      children: [
        child,
        IgnorePointer(
          child: ValueListenableBuilder<int?>(
            valueListenable: _caption,
            builder: (context, i, _) => Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 0, 14, MediaQuery.of(context).padding.bottom + 104),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0, .25), end: Offset.zero).animate(a), child: c),
                  ),
                  child: i == null ? const SizedBox.shrink() : _Caption(key: ValueKey(i), i: i),
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: ValueListenableBuilder<Offset?>(
            valueListenable: _dot,
            builder: (_, at, _) => at == null
                ? const SizedBox.shrink()
                : Positioned(
                    left: at.dx - 30,
                    top: at.dy - 30,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(at),
                      tween: Tween(begin: 1.6, end: 1),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      builder: (_, s, _) => Transform.scale(
                        scale: s,
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: DJ.gold.withValues(alpha: .35),
                            border: Border.all(color: DJ.gold, width: 3),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    ),
  );
}

class _Caption extends StatelessWidget {
  const _Caption({super.key, required this.i});
  final int i;
  @override
  Widget build(BuildContext context) {
    final (step, say) = tour[i];
    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: const Color(0xF20E3242),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: DJ.gold.withValues(alpha: .7), width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text(step.toUpperCase(), style: dj(11.5, weight: 850, color: DJ.gold, spacing: .12))),
                Text('${i + 1} / ${tour.length}', style: dj(11.5, weight: 700, color: Colors.white54)),
              ],
            ),
            const SizedBox(height: 6),
            Text(say, style: dj(15.5, weight: 600, color: Colors.white, height: 1.38)),
          ],
        ),
      ),
    );
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final ms = const String.fromEnvironment('TOUR_MS').split(',').where((s) => s.isNotEmpty).map(int.parse).toList();

  testWidgets('artisan tour', (t) async {
    Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
    DateTime? start;
    var length = 0;

    /// Next line: its caption shows and its voice starts (timestamp for the sound track).
    Future<void> say(int i) async {
      if (start != null) {
        final left = length - DateTime.now().difference(start!).inMilliseconds;
        if (left > 0) await wait(left);
      }
      _caption.value = i;
      start = DateTime.now();
      length = (i < ms.length ? ms[i] : 5000) + 650;
      // ignore: avoid_print
      print('TOUR_SEG $i ${start!.millisecondsSinceEpoch}');
    }

    Future<bool> appear(Finder f, {int ms = 15000}) async {
      final until = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(until)) {
        if (f.evaluate().isNotEmpty) return true;
        await wait(200);
      }
      // ignore: avoid_print
      print('TOUR_MISS $f');
      return false;
    }

    Future<void> tap(Finder f) async {
      if (!await appear(f)) return;
      try {
        await t.ensureVisible(f.first);
      } catch (_) {}
      await wait(450);
      final at = t.getCenter(f.first);
      _dot.value = at;
      await wait(700);
      await t.tapAt(at);
      await wait(300);
      _dot.value = null;
    }

    Future<void> type(Finder f, String text) async {
      if (!await appear(f)) return;
      await t.ensureVisible(f.first);
      for (var n = 1; n <= text.length; n++) {
        await t.enterText(f.first, text.substring(0, n));
        await wait(110);
      }
    }

    /// Scrolls the page smoothly, like a thumb would.
    Future<void> scroll(double by, {int ms = 1400}) async {
      final pages = find.byWidgetPredicate((w) => w is Scrollable && (w.axisDirection == AxisDirection.down));
      if (pages.evaluate().isEmpty) return;
      Finder best = pages.first;
      var size = 0.0;
      for (var k = 0; k < pages.evaluate().length; k++) {
        final r = t.getSize(pages.at(k));
        if (r.height * r.width > size) {
          size = r.height * r.width;
          best = pages.at(k);
        }
      }
      await t.timedDrag(best, Offset(0, -by), Duration(milliseconds: ms));
      await wait(300);
    }

    T read<T>() => Provider.of<T>(t.element(find.byType(DjobsApp)), listen: false);
    void popAll() => navigatorKey.currentState?.popUntil((r) => r.isFirst);
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await wait(600);
    }

    await t.pumpWidget(
      _TourFrame(
        child: MultiProvider(
          providers: [Provider<DjobsApi>(create: (_) => _fakeServer()), ...djobsProviders().skip(1)],
          child: Builder(builder: (c) => MediaQuery.fromView(view: View.of(c), child: const DjobsApp())),
        ),
      ),
    );
    await wait(2500);

    // ───── joining ─────
    await say(0);
    await say(1);
    await wait(1600);
    await tap(find.text('I’m an artisan'));
    await say(2);
    await wait(1800);
    await tap(find.text('Join as an artisan'));
    await say(3);
    await wait(1200);
    await type(find.byType(TextField), '0244123456');
    await wait(400);
    FocusManager.instance.primaryFocus?.unfocus();

    // ───── registration ─────
    await say(4);
    popAll();
    read<SessionStore>().me = ArtisanProfile(id: 'demo', name: 'Kwame Mensah', email: '', phone: '0244123456');
    read<SessionStore>().setPendingChange(null);
    await wait(2600);
    await scroll(260);
    await say(5);
    await scroll(380, ms: 2200);
    await wait(800);
    await scroll(380, ms: 2200);
    await say(6);
    read<SessionStore>().saveProfile(
      trade: 'Plumber',
      tradeCode: 'plumbing',
      districtCode: 'GA-ADT',
      regionCode: 'GA',
      termsVersion: '1',
      skills: const ['plumbing0', 'plumbing1'],
      pending: const [],
      areas: const ['Adentan', 'Madina'],
      years: 9,
    );
    await wait(2600);
    await scroll(300);
    await say(7);
    await scroll(420, ms: 2400);
    await wait(900);
    await scroll(420, ms: 2400);
    await say(8);
    await scroll(420, ms: 2400);
    await say(9);
    read<SessionStore>()
      ..me!.verification = Verification.submitted
      ..setPendingChange(null);
    await wait(3500);

    // ───── approved: the jobs ─────
    await say(10);
    _approved = true;
    read<SessionStore>()
      ..me!.verification = Verification.verified
      ..me!.regId = 'DJ-ADT-04127'
      ..me!.ghanaCard = 'GHA-712345678-9'
      ..setPendingChange(null);
    await wait(1500);
    final work = read<WorkStore>();
    await say(11);
    await wait(2600);
    await tap(find.byType(PostCard));
    await say(12);
    await wait(1500);
    await scroll(420, ms: 1800);
    await type(find.byType(TextField), '250');
    await wait(400);
    final note = find.byType(TextField);
    if (note.evaluate().length > 1) await type(note.at(1), 'I can come today.');
    FocusManager.instance.primaryFocus?.unfocus();
    await say(13);
    await wait(1500);
    await tap(find.textContaining('Send ₵'));
    await wait(1800);
    popAll(); // back to the jobs list, where the booking shows up
    await say(14);
    await appear(find.text('Start travelling (own transport)'), ms: 20000);

    await wait(2500);
    await tap(find.text('Start travelling (own transport)'));
    await say(15);
    await wait(2200);
    await tap(find.text('I’ve arrived'));
    await say(16);
    await wait(3500);
    await tap(find.textContaining('& start work'));
    await say(17);
    await wait(1200);
    final buy = find.text('Buy materials & send estimate');
    if (await appear(buy, ms: 3000)) {
      await t.ensureVisible(buy);
      _dot.value = t.getCenter(buy);
      await wait(1800);
      _dot.value = null;
    }
    await say(18);
    // Two real photos of finished work, as if just taken.
    final j = work.job;
    if (j != null) {
      final dir = Directory.systemTemp.createTempSync('tour');
      final picks = <DraftMedia>[];
      for (final n in ['plumbing', 'handyman']) {
        final f = File('${dir.path}/$n.jpg')..writeAsBytesSync((await rootBundle.load('assets/images/categories/$n.jpg')).buffer.asUint8List());
        picks.add(DraftMedia(kind: 'photo', path: f.path));
      }
      WorkDrafts.keep('work_done:${j.serverId ?? j.id}', picks);
    }
    await wait(1500);
    await tap(find.text('Complete job'));
    await say(19);
    await wait(2500);
    await scroll(200);
    await say(20);
    await wait(1800);
    await tap(find.textContaining('Mark complete'));
    await say(21);
    await wait(6000);

    // ───── money and the other tabs ─────
    await say(22);
    await tap(find.text('Earnings'));
    await wait(2000);
    await scroll(250);
    await say(23);
    await tap(find.text('Withdraw to MoMo'));
    await wait(3200);
    await back();
    await say(24);
    await tap(find.text('Market'));
    await wait(2500);
    await scroll(300);
    await say(25);
    await tap(find.text('Grow'));
    await wait(2500);
    await say(26);
    await tap(find.text('Jobs'));
    await wait(1000);
    await tap(find.byType(PersonAvatar));
    await wait(2000);
    await scroll(300);
    await say(27);
    final help = find.text('Report a problem');
    if (await appear(help, ms: 3000)) {
      await t.ensureVisible(help);
      await wait(500);
      _dot.value = t.getCenter(help);
      await wait(1600);
      _dot.value = null;
    }
    await scroll(250);
    await say(28);
    await back();
    await wait(length + 1500); // the last line plays to its end

    _caption.value = null;
    await wait(1500);
  });
}
