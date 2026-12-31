import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';
import 'package:djobs/core/auth/account.dart';
import 'package:djobs/core/realtime/realtime.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/widgets/motion.dart';
import 'package:djobs/core/widgets/ui.dart';

/// One notification (GET /me/notifications).
class AppNote {
  AppNote({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.data,
    this.readAt,
    this.at,
  });
  final String id, title, body, type;
  final Map<String, dynamic> data;
  DateTime? readAt;
  final DateTime? at;
  bool get unread => readAt == null;

  static String _s(Object? v) => v == null ? '' : '$v'.trim();

  static AppNote? from(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final data = m['data'] is Map
        ? Map<String, dynamic>.from(m['data'] as Map)
        : <String, dynamic>{};
    final title = _s(m['title']).isNotEmpty
        ? _s(m['title'])
        : _s(data['title']);
    final body = [
      m['body'],
      m['message'],
      m['text'],
      data['body'],
      data['message'],
    ].map(_s).firstWhere((x) => x.isNotEmpty, orElse: () => '');
    if (title.isEmpty && body.isEmpty) return null;
    return AppNote(
      id: _s(m['id']),
      title: title.isEmpty ? 'D-JOBS' : title,
      body: body,
      type: _s(m['type']).isNotEmpty ? _s(m['type']) : _s(data['type']),
      data: data,
      readAt: DateTime.tryParse(_s(m['read_at'])),
      at: DateTime.tryParse(_s(m['created_at']))?.toLocal(),
    );
  }
}

/// The number on the bell, per side (customer, artisan, business).
class NotificationsStore extends ChangeNotifier {
  NotificationsStore(this.api);
  final DjobsApi? api;
  final Map<String, int> _unread = {};

  int unread(String side) => _unread[side] ?? 0;

  void setUnread(String side, int n) {
    if (_unread[side] == n) return;
    _unread[side] = n < 0 ? 0 : n;
    notifyListeners();
  }

  /// GET /me/notifications/unread. Quiet on failure (signed out, offline): the badge stays.
  Future<void> refresh(String side) async {
    final a = api;
    if (a == null) return;
    try {
      final r = await a
          .unreadNotifications(as: side)
          .timeout(const Duration(seconds: 15));
      setUnread(side, countFrom(r));
    } catch (_) {}
  }

  static int countFrom(Map r) {
    Object? v = r['count'] ?? r['unread'] ?? r['total'];
    final d = r['data'];
    if (v == null && d is Map) v = d['count'] ?? d['unread'] ?? d['total'];
    if (v == null && d is num) v = d;
    return v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
  }
}

/// A bell with the unread number, kept fresh (on open, every minute, when the app
/// comes back and when a live event or push arrives).
class NotificationBell extends StatefulWidget {
  const NotificationBell({
    super.key,
    required this.side,
    required this.builder,
  });
  final String side;
  final Widget Function(BuildContext context, int unread) builder;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with WidgetsBindingObserver {
  Timer? _tick;
  StreamSubscription<LiveEvent>? _live;

  NotificationsStore? get _store {
    try {
      return context.read<NotificationsStore>();
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _store?.refresh(widget.side);
      try {
        _live = context.read<Realtime>().events.listen(
          (_) => _store?.refresh(widget.side),
        );
      } catch (_) {}
    });
    _tick = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _store?.refresh(widget.side),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _store?.refresh(widget.side);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _live?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    int n = 0;
    try {
      n = context.watch<NotificationsStore>().unread(widget.side);
    } catch (_) {}
    return widget.builder(context, n);
  }
}

/// The small count on a bell: "3", "99+", nothing at 0. Pops in when it changes.
class BellBadge extends StatelessWidget {
  const BellBadge({super.key, required this.count, required this.child});
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        right: -2,
        top: -2,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (c, a) => ScaleTransition(
            scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
            child: c,
          ),
          child: count <= 0
              ? const SizedBox.shrink(key: ValueKey(0))
              : Container(
                  key: ValueKey(count),
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DJ.red,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: DJ.paper, width: 1.5),
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: dj(10.5, weight: 800, color: Colors.white),
                  ),
                ),
        ),
      ),
    ],
  );
}

/// Opens the notifications for one side.
Future<void> openNotifications(BuildContext context, String side) =>
    djPush(context, NotificationsScreen(side: side));

/// The list (newest first): All / Unread, grouped by day, tap to read in full.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.side});
  final String side;
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _list = <AppNote>[];
  final _open = <String>{};
  final _scroll = ScrollController();
  bool _unreadOnly = false,
      _loading = true,
      _more = false,
      _loadingMore = false,
      _markingAll = false;
  int _page = 1;
  String? _error, _moreError;
  int _ask = 0;

  /// The server doesn't have notifications yet (404).
  bool _notYet = false;

  DjobsApi get _api => context.read<DjobsApi>();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300)
        _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _syncBadge() {
    try {
      context.read<NotificationsStore>().refresh(widget.side);
    } catch (_) {}
  }

  List<AppNote> _rows(Map r) => [
    for (final x
        in (r['data'] is List
            ? r['data'] as List
            : (r['data'] is Map && (r['data'] as Map)['data'] is List
                  ? (r['data'] as Map)['data'] as List
                  : const [])))
      ?AppNote.from(x),
  ];

  bool _hasMore(Map r, int got) {
    final meta = r['meta'] is Map
        ? r['meta'] as Map
        : (r['data'] is Map && (r['data'] as Map)['meta'] is Map
              ? (r['data'] as Map)['meta'] as Map
              : null);
    if (meta != null &&
        meta['current_page'] is num &&
        meta['last_page'] is num) {
      return (meta['current_page'] as num) < (meta['last_page'] as num);
    }
    final links = r['links'];
    if (links is Map && links.containsKey('next')) return links['next'] != null;
    return got >= 30;
  }

  Future<void> _load() async {
    final ask = ++_ask;
    setState(() {
      _loading = true;
      _error = null;
      _moreError = null;
      _notYet = false;
    });

    try {
      final r = await _api
          .listNotifications(as: widget.side, unreadOnly: _unreadOnly)
          .timeout(const Duration(seconds: 20));
      if (!mounted || ask != _ask) return;
      final rows = _rows(r);
      setState(() {
        _list
          ..clear()
          ..addAll(rows);
        _page = 1;
        _more = _hasMore(r, rows.length);
        _loading = false;
      });
      _syncBadge();
    } on ApiException catch (e) {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        // Not on this server yet: say so calmly, not as an error.
        _notYet = const {404, 405, 501}.contains(e.status);
        _error = _notYet
            ? null
            : e.offline
            ? 'No connection. Check your data, then try again.'
            : (e.message.isEmpty
                  ? 'Couldn’t load your notifications.'
                  : e.message);
      });
    } on TimeoutException {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        _error = 'D-JOBS is taking too long to answer. Try again.';
      });
    } catch (_) {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loading = false;
        _error = 'Couldn’t load your notifications.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _loading) return;
    final ask = _ask;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final r = await _api
          .listNotifications(
            as: widget.side,
            unreadOnly: _unreadOnly,
            page: _page + 1,
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted || ask != _ask) return;
      final rows = _rows(r)
          .where((n) => !_list.any((x) => x.id == n.id && n.id.isNotEmpty))
          .toList();
      setState(() {
        _list.addAll(rows);
        _page++;
        _more = _hasMore(r, rows.length) && rows.isNotEmpty;
      });
    } catch (_) {
      if (mounted)
        setState(() => _moreError = 'Couldn’t load more. Tap to try again.');
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _tap(AppNote n) async {
    HapticFeedback.selectionClick();
    setState(() => _open.contains(n.id) ? _open.remove(n.id) : _open.add(n.id));
    if (!n.unread || n.id.isEmpty) return;
    // Read at once on screen; put back if the server says no.
    setState(() => n.readAt = DateTime.now());
    _bump(-1);
    try {
      await _api
          .markNotificationRead(n.id)
          .timeout(const Duration(seconds: 15));
      // The screens it is about look again now (a job, a payment).
      try {
        if (mounted)
          context.read<Realtime>().inject(
            LiveEvent(n.type.isEmpty ? 'notification' : n.type, n.data),
          );
      } catch (_) {}
    } catch (_) {
      if (!mounted) return;
      setState(() => n.readAt = null);
      _bump(1);
    }
  }

  void _bump(int by) {
    try {
      final s = context.read<NotificationsStore>();
      s.setUnread(widget.side, s.unread(widget.side) + by);
    } catch (_) {}
  }

  Future<void> _readAll() async {
    if (_markingAll) return;
    HapticFeedback.mediumImpact();
    final before = {for (final n in _list) n.id: n.readAt};
    setState(() {
      _markingAll = true;
      for (final n in _list) {
        n.readAt ??= DateTime.now();
      }
    });
    try {
      context.read<NotificationsStore>().setUnread(widget.side, 0);
    } catch (_) {}
    try {
      await _api
          .markAllNotificationsRead(as: widget.side)
          .timeout(const Duration(seconds: 15));
      if (_unreadOnly && mounted) setState(_list.clear);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        for (final n in _list) {
          n.readAt = before[n.id];
        }
      });
      _syncBadge();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            e is ApiException && e.offline
                ? 'No connection. Try again when you have data.'
                : 'Couldn’t mark them as read. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  String _day(DateTime? t) {
    if (t == null) return 'Earlier';
    final now = DateTime.now();
    final d = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(t.year, t.month, t.day)).inDays;
    if (d == 0) return 'Today';
    if (d == 1) return 'Yesterday';
    if (d < 7) return DateFormat('EEEE').format(t);
    return DateFormat('d MMMM').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final anyUnread = _list.any((n) => n.unread);
    final groups = <String, List<AppNote>>{};
    for (final n in _list) {
      groups.putIfAbsent(_day(n.at), () => []).add(n);
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                TopBar(
                  title: 'Notifications',
                  onBack: () => Navigator.pop(context),
                  trailing: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: anyUnread ? 1 : 0,
                    child: Tap(
                      onTap: anyUnread && !_markingAll ? _readAll : null,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Mark all read',
                          style: dj(13.5, weight: 750, color: DJ.teal),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  child: SlideTabs(
                    labels: const ['All', 'Unread'],
                    index: _unreadOnly ? 1 : 0,
                    onChanged: (i) {
                      if ((i == 1) == _unreadOnly) return;
                      setState(() => _unreadOnly = i == 1);
                      _load();
                    },
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: DJ.teal,
                    onRefresh: _load,
                    child: AnimatedSwitcher(
                      duration: Duration(milliseconds: calm(context) ? 0 : 260),
                      child: _loading && _list.isEmpty
                          ? ListView(
                              key: const ValueKey('loading'),
                              padding: const EdgeInsets.all(20),
                              children: [
                                for (var i = 0; i < 5; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Shimmer(height: 76, radius: 18),
                                  ),
                              ],
                            )
                          : _notYet && _list.isEmpty
                          ? const _Empty(
                              key: ValueKey('soon'),
                              icon: Symbols.notifications_active_rounded,
                              title: 'Notifications are coming soon',
                              body: 'Updates about your jobs and money will show up here. For now, you still get them by SMS.',
                            )
                          : _error != null && _list.isEmpty
                          ? _Empty(
                              key: const ValueKey('error'),
                              icon: Symbols.cloud_off_rounded,
                              title: 'Couldn’t load',
                              body: _error!,
                              action: ('Try again', _load),
                            )
                          : _list.isEmpty
                          ? _Empty(
                              key: ValueKey('empty$_unreadOnly'),
                              icon: _unreadOnly
                                  ? Symbols.mark_email_read_rounded
                                  : Symbols.notifications_off_rounded,
                              title: _unreadOnly
                                  ? 'Nothing unread'
                                  : 'You’re all caught up',
                              body: _unreadOnly
                                  ? 'You’ve read everything. New ones show up here.'
                                  : 'Updates about your jobs and money will show up here.',
                            )
                          : ListView(
                              key: ValueKey('list$_unreadOnly'),
                              controller: _scroll,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                              children: [
                                for (final g in groups.entries) ...[
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      6,
                                      12,
                                      6,
                                      8,
                                    ),
                                    child: Text(
                                      g.key.toUpperCase(),
                                      style: dj(
                                        11.5,
                                        weight: 800,
                                        color: DJ.mute,
                                        spacing: .1,
                                      ),
                                    ),
                                  ),
                                  for (final (i, n) in g.value.indexed)
                                    Rise(
                                      key: ValueKey('n${n.id}${n.title}'),
                                      index: i.clamp(0, 6),
                                      child: _NoteTile(
                                        note: n,
                                        open: _open.contains(n.id),
                                        onTap: () => _tap(n),
                                      ),
                                    ),
                                ],
                                if (_loadingMore)
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Center(
                                      child: Spinner(size: 22, color: DJ.teal),
                                    ),
                                  ),
                                if (_moreError != null)
                                  Tap(
                                    onTap: _loadMore,
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        _moreError!,
                                        textAlign: TextAlign.center,
                                        style: dj(
                                          13,
                                          weight: 700,
                                          color: DJ.red,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _ago(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  if (d.inDays < 7) return '${d.inDays} d';
  return DateFormat('d MMM').format(t);
}

(IconData, Color) _look(String type) => switch (type) {
  'payment' ||
  'payout' ||
  'paid' ||
  'refund' => (Symbols.payments_rounded, DJ.gold),
  'job' || 'estimate' || 'booking' || 'hire' => (Symbols.work_rounded, DJ.teal),
  'chat' || 'message' => (Symbols.chat_rounded, const Color(0xFF7B61FF)),
  'case' ||
  'support' => (Symbols.support_agent_rounded, const Color(0xFFE8710A)),
  'app_update' || 'update' => (Symbols.system_update_rounded, DJ.brandTeal),
  _ => (Symbols.notifications_rounded, DJ.navy),
};

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.note,
    required this.open,
    required this.onTap,
  });
  final AppNote note;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, tone) = _look(note.type);
    final unread = note.unread;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unread ? DJ.tealSoft.withValues(alpha: .55) : DJ.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unread ? DJ.teal.withValues(alpha: .3) : DJ.line,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: tone, size: 22, fill: 1),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            note.title,
                            maxLines: open ? 4 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: dj(
                              14.5,
                              weight: unread ? 800 : 650,
                              color: DJ.navy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_ago(note.at), style: dj(11.5, color: DJ.mute)),
                      ],
                    ),
                    if (note.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        alignment: Alignment.topLeft,
                        child: Text(
                          note.body,
                          maxLines: open ? 20 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: dj(13.5, color: DJ.mute, height: 1.4),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: unread
                    ? Container(
                        key: const ValueKey('dot'),
                        margin: const EdgeInsets.only(left: 8, top: 6),
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: DJ.gold,
                          shape: BoxShape.circle,
                        ),
                      )
                    : const SizedBox(key: ValueKey('none'), width: 0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });
  final IconData icon;
  final String title, body;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(32, 80, 32, 32),
    children: [
      PopIn(
        child: Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: DJ.tealSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 40, color: DJ.teal),
          ),
        ),
      ),
      const SizedBox(height: 18),
      Text(title, textAlign: TextAlign.center, style: djDisplay(22)),
      const SizedBox(height: 6),
      Text(
        body,
        textAlign: TextAlign.center,
        style: dj(14, color: DJ.mute, height: 1.45),
      ),
      if (action != null) ...[
        const SizedBox(height: 18),
        Center(
          child: DjButton(
            action!.$1,
            expand: false,
            icon: Symbols.refresh_rounded,
            variant: BtnVariant.secondary,
            onPressed: action!.$2,
          ),
        ),
      ],
    ],
  );
}

/// The unread count for [side], or 0 when there is no notifications store here.
int unreadOf(BuildContext context, String side) {
  try {
    return context.watch<NotificationsStore>().unread(side);
  } catch (_) {
    return 0;
  }
}

/// Whether someone is signed in (false when there is no account store here).
bool signedInHere(BuildContext context) {
  try {
    return context.watch<AccountStore>().user != null;
  } catch (_) {
    return false;
  }
}
