import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:djobs/core/api/api_client.dart';
import 'package:djobs/core/api/djobs_api.dart';

/// Where Reverb (Pusher protocol) runs. Given at build time, like the Maps key:
///   --dart-define=REVERB_HOST=… --dart-define=REVERB_KEY=…
/// Without them the app simply checks for updates on a timer instead.
const reverbHost = String.fromEnvironment('REVERB_HOST');
const reverbKey = String.fromEnvironment('REVERB_KEY');
const reverbPort = int.fromEnvironment('REVERB_PORT', defaultValue: 443);
const reverbScheme = String.fromEnvironment('REVERB_SCHEME', defaultValue: 'wss');

/// Something happened for the signed-in user, e.g. `message.created` with `job_id`.
class LiveEvent {
  const LiveEvent(this.name, this.data);
  final String name;
  final Json data;
  String? get jobId => data['job_id'] as String?;
  @override
  String toString() => 'LiveEvent($name, $data)';
}

/// The live connection: one private channel, `private-user.{id}`. It reconnects by itself
/// (with growing pauses) and never throws to the app: when it's down, screens keep polling.
class Realtime extends ChangeNotifier {
  Realtime(this.api, {String host = reverbHost, String key = reverbKey, this.port = reverbPort, this.scheme = reverbScheme}) : _host = host, _key = key;
  final int port;
  final String scheme;
  final DjobsApi api;
  final String _host, _key;

  bool get configured => _host.isNotEmpty && _key.isNotEmpty;
  bool connected = false;

  final _events = StreamController<LiveEvent>.broadcast();
  Stream<LiveEvent> get events => _events.stream;

  /// A push notification arrived (or was tapped): screens refresh as for a live event.
  void inject(LiveEvent e) {
    if (!_events.isClosed) _events.add(e);
  }


  WebSocket? _ws;
  String? _user;
  Timer? _ping, _retry;
  int _fails = 0;
  bool _stopped = true;

  /// Start (or switch) to [userId]'s channel. Safe to call again with the same id.
  void start(String userId) {
    if (!configured || (_user == userId && !_stopped)) return;
    stop();
    _user = userId;
    _stopped = false;
    _connect();
  }

  void stop() {
    _stopped = true;
    _ping?.cancel();
    _retry?.cancel();
    _ws?.close();
    _ws = null;
    if (connected) {
      connected = false;
      notifyListeners();
    }
  }

  Future<void> _connect() async {
    try {
      final ws = await WebSocket.connect('$scheme://$_host:$port/app/$_key?protocol=7&client=djobs-flutter&version=1.0').timeout(const Duration(seconds: 15));
      if (_stopped) {
        await ws.close();
        return;
      }
      _ws = ws;
      ws.listen(_onFrame, onDone: _lost, onError: (_) => _lost(), cancelOnError: true);
    } catch (_) {
      _lost();
    }
  }

  Future<void> _onFrame(dynamic raw) async {
    final Json m;
    try {
      m = jsonDecode('$raw') as Json;
    } catch (_) {
      return;
    }
    final event = '${m['event']}';
    final data = m['data'] is String ? _decode(m['data'] as String) : (m['data'] as Json? ?? const {});
    switch (event) {
      case 'pusher:connection_established':
        final timeout = (data['activity_timeout'] as num?)?.toInt() ?? 30;
        _ping?.cancel();
        _ping = Timer.periodic(Duration(seconds: timeout), (_) => _send('pusher:ping', const {}));
        await _subscribe('${data['socket_id']}');
      case 'pusher:ping':
        _send('pusher:pong', const {});
      case 'pusher_internal:subscription_succeeded':
        _fails = 0;
        connected = true;
        notifyListeners();
      case 'pusher:error' || 'pusher:pong':
        break;
      default:
        if (event.startsWith('pusher')) return;
        // Laravel may send "message.created", ".message.created" or "App\\Events\\…".
        final name = event.startsWith('.') ? event.substring(1) : event.split('\\').last;
        _events.add(LiveEvent(name, data));
    }
  }

  Future<void> _subscribe(String socketId) async {
    final channel = 'private-user.$_user';
    try {
      final r = await api.authoriseChannel(socketId, channel);
      _send('pusher:subscribe', {'channel': channel, 'auth': r['auth']});
    } on ApiException {
      _lost();
    }
  }

  void _send(String event, Object data) {
    try {
      _ws?.add(jsonEncode({'event': event, 'data': data}));
    } catch (_) {}
  }

  static Json _decode(String s) {
    try {
      return jsonDecode(s) as Json;
    } catch (_) {
      return const {};
    }
  }

  void _lost() {
    _ping?.cancel();
    _ws = null;
    if (connected) {
      connected = false;
      notifyListeners();
    }
    if (_stopped) return;
    // 2 s, 4 s, 8 s … up to a minute, with a little jitter.
    final wait = min(60, 2 << min(_fails++, 5)) + Random().nextInt(3);
    _retry?.cancel();
    _retry = Timer(Duration(seconds: wait), _connect);
  }

  @override
  void dispose() {
    stop();
    _events.close();
    super.dispose();
  }
}
