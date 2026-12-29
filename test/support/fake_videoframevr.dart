import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A stand-in for VideoFrameVR's remote control, behaving as its source does.
///
/// Reports at once to a new client, then every second, and at once when what
/// plays changes. Always reports speed 1, takes a seek or a pause, ignores a
/// speed, and drops a client that has been silent for three seconds.
class FakeVideoFrameVr {
  static const _reportEvery = Duration(seconds: 1);
  static const _silence = Duration(seconds: 3);

  final ServerSocket _server;
  final Map<Socket, DateTime> _heard = {};
  late final Timer _reports;
  late final Timer _silenceCheck;

  /// Everything clients asked for, pings left out.
  final List<Map<String, Object?>> requests = [];
  int accepted = 0;
  int droppedForSilence = 0;

  String? _path;
  double _duration = 0;
  double _position = 0;
  int _state = 1;
  DateTime _since = DateTime.now();

  FakeVideoFrameVr._(this._server) {
    _server.listen(_accept);
    _reports = Timer.periodic(_reportEvery, (_) => _report());
    _silenceCheck = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final now = DateTime.now();
      for (final MapEntry(key: socket, value: heard) in [..._heard.entries]) {
        if (now.difference(heard) <= _silence) continue;
        droppedForSilence++;
        _drop(socket);
      }
    });
  }

  static Future<FakeVideoFrameVr> start() async => FakeVideoFrameVr._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
  );

  int get port => _server.port;
  int get clients => _heard.length;

  double get position => _state == 0
      ? _position + DateTime.now().difference(_since).inMicroseconds / 1e6
      : _position;

  void open(
    String path, {
    double at = 0,
    double duration = 600,
    bool playing = true,
  }) {
    _path = path;
    _duration = duration;
    _set(at, playing ? 0 : 1);
  }

  void pause() => _set(position, 1);

  void reachEnd() => _set(_duration, 2);

  void closeVideo() {
    _path = null;
    _report();
  }

  /// The headset drops off the network.
  void vanish() => [..._heard.keys].forEach(_drop);

  Future<void> stop() async {
    _reports.cancel();
    _silenceCheck.cancel();
    vanish();
    await _server.close();
  }

  void _set(double position, int state) {
    _position = position;
    _state = state;
    _since = DateTime.now();
    _report();
  }

  void _accept(Socket socket) {
    accepted++;
    _heard[socket] = DateTime.now();
    socket.add(_packet());
    final buffer = <int>[];
    socket.listen(
      (chunk) {
        buffer.addAll(chunk);
        while (buffer.length >= 4) {
          final length = ByteData.sublistView(
            Uint8List.fromList(buffer),
            0,
            4,
          ).getUint32(0, Endian.little);
          if (buffer.length < 4 + length) break;
          final body = utf8.decode(buffer.sublist(4, 4 + length));
          buffer.removeRange(0, 4 + length);
          _heard[socket] = DateTime.now();
          if (length > 0) _act(jsonDecode(body) as Map<String, Object?>);
        }
      },
      onError: (_) => _drop(socket),
      onDone: () => _drop(socket),
      cancelOnError: true,
    );
  }

  void _act(Map<String, Object?> request) {
    requests.add(request);
    if (request['path'] case final String path) {
      open(path);
      return;
    }
    final time = request['currentTime'] as num?;
    final state = request['playerState'] as int?;
    if (time == null && state == null) return;
    _set(time?.toDouble() ?? position, state ?? _state);
  }

  void _drop(Socket socket) {
    _heard.remove(socket);
    socket.destroy();
  }

  void _report() {
    for (final socket in [..._heard.keys]) {
      socket.add(_packet());
    }
  }

  Uint8List _packet() {
    final path = _path;
    if (path == null) return Uint8List(4);
    final body = utf8.encode(
      jsonEncode({
        'path': path,
        'duration': _duration,
        'currentTime': position,
        'playbackSpeed': 1.0,
        'playerState': _state,
      }),
    );
    final packet = Uint8List(4 + body.length)..setAll(4, body);
    ByteData.sublistView(packet).setUint32(0, body.length, Endian.little);
    return packet;
  }
}

/// Polls until [condition] holds, so a test never waits longer than it has to.
///
/// Fails when it never does, naming what was waited for.
Future<void> eventually(
  bool Function() condition,
  String what, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Never happened: $what', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
