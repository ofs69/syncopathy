import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/handy_rpc.dart';
import 'package:syncopathy/player/hsp_clock_sync.dart';

/// The Handy initiates the connection. Keep listening across power cycles,
/// but never let a second connection displace an active device.
class HandyLanServer {
  static const defaultPort = 8845;
  final HttpServer _http;
  final String _path;
  final Signal<int> minStroke;
  final Signal<int> maxStroke;
  final void Function(HandyLanSession) onReady;
  final void Function(Object?) onLost;
  final void Function() onAttached;
  HandyLanSession? _active;
  bool _upgrading = false;
  bool _closed = false;
  int get port => _http.port;

  HandyLanServer._(
    this._http,
    this._path,
    this.minStroke,
    this.maxStroke,
    this.onAttached,
    this.onReady,
    this.onLost,
  ) {
    _http.idleTimeout = const Duration(seconds: 5);
    _http.listen(
      _accept,
      onError: (Object error) {
        if (!_closed && _active == null) onLost(error);
      },
    );
  }

  static Future<HandyLanServer> bind({
    required String host,
    required String path,
    required Signal<int> minStroke,
    required Signal<int> maxStroke,
    required void Function() onAttached,
    required void Function(HandyLanSession) onReady,
    required void Function(Object?) onLost,
    int port = defaultPort,
  }) async {
    final address = InternetAddress(host);
    if (address.type != InternetAddressType.IPv4 ||
        address == InternetAddress.anyIPv4 ||
        !RegExp(r'^/handy/[a-f0-9]{24}$').hasMatch(path)) {
      throw ArgumentError('Invalid Handy listener address or pairing path');
    }
    final http = await HttpServer.bind(address, port);
    return HandyLanServer._(
      http,
      path,
      minStroke,
      maxStroke,
      onAttached,
      onReady,
      onLost,
    );
  }

  Future<void> _accept(HttpRequest request) async {
    if (_closed ||
        _upgrading ||
        _active != null ||
        request.uri.path != _path ||
        request.headers['origin'] != null ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close().catchError((_) {});
      return;
    }
    _upgrading = true;
    try {
      final socket = await WebSocketTransformer.upgrade(
        request,
        compression: CompressionOptions.compressionOff,
      );
      if (_closed) {
        await socket.close();
        return;
      }
      final session = _active = HandyLanSession._(socket, minStroke, maxStroke);
      onAttached();
      Object? failure;
      try {
        await session.initialize();
        if (!_closed && !session.closed) onReady(session);
        failure = await session.done;
      } catch (error) {
        failure = error;
      } finally {
        await session.close();
        _active = null;
      }
      if (!_closed) onLost(failure);
    } catch (error) {
      if (!_closed) onLost(error);
    } finally {
      _upgrading = false;
    }
  }

  Future<void> close({
    Future<void> Function(HandyLanSession)? afterStop,
  }) async {
    if (_closed) return;
    _closed = true;
    try {
      await _active?.close(afterStop: afterStop);
    } finally {
      await _http.close(force: true);
    }
  }
}

class HandyLanSession extends HandyRpc {
  final WebSocket _socket;
  final _pending = <int, Completer<Response?>>{};
  final _done = Completer<Object?>();
  Future<Object?> get done => _done.future;
  bool get closed => _done.isCompleted;
  int _nextId = 0;
  int roundTripMs = 0;
  Mode? _mode;
  Future<void>? _closing;

  HandyLanSession._(this._socket, super.strokeRangeMin, super.strokeRangeMax) {
    _socket.pingInterval = const Duration(seconds: 5);
    _socket.listen(_receive, onDone: () => _finish(null), onError: _finish);
  }

  @override
  int serverTime() => DateTime.now().millisecondsSinceEpoch;

  Future<void> initialize() async {
    final reply = await sendRequestFuture(
      Request(requestPublicInfoGet: RequestPublicInfoGet()),
    );
    final info = verifiedHandyInfo(reply);
    await syncStroke();
    final caps = await getCapabilities();
    final sync = await aggregateClockSync(
      tries: 5,
      delay: const Duration(milliseconds: 25),
      sample: () async {
        final start = serverTime();
        final clock = await getClockOffset();
        final rtd = serverTime() - start;
        if (clock == null) throw StateError('No device clock');
        return (rtd: rtd, offset: start + rtd / 2 - clock.time);
      },
    );
    roundTripMs = max(1, sync.averageRtd);
    if (await setClockOffset(sync.averageOffset, rtd: roundTripMs) == null) {
      throw StateError('Clock sync failed');
    }
    final mode = await sendRequestFuture(_modeRequest(Mode.MODE_HSP));
    if (mode == null || mode.hasError()) throw StateError('HSP unavailable');
    _mode = Mode.MODE_HSP;
    telemetry.start(caps, info);
  }

  void _receive(dynamic frame) {
    if (closed) return;
    try {
      if (frame is! List<int> || frame.isEmpty || frame.length > 65536) {
        throw const FormatException('Invalid Handy frame');
      }
      final message = RpcMessage.fromBuffer(frame);
      switch (message.whichMessage()) {
        case RpcMessage_Message.response:
          final reply = message.response;
          final pending = _pending.remove(reply.id);
          if (pending == null) return;
          pending.complete(reply);
          if (!reply.hasError()) handleResult(reply);
        case RpcMessage_Message.notification:
          handleNotification(message);
        case RpcMessage_Message.request:
          _answer(message.request);
        case RpcMessage_Message.requests:
          for (final request in message.requests.requests) {
            _answer(request);
          }
        case RpcMessage_Message.notSet:
          throw const FormatException('Empty Handy frame');
      }
    } catch (error) {
      _abort(error);
    }
  }

  void _answer(Request request) {
    final reply = Response(id: request.id);
    if (request.hasRequestServerTimeGet()) {
      reply.responseServerTimeGet = ResponseServerTimeGet(
        time: Int64(serverTime()),
      );
    } else if (request.hasRequestConnectedGet()) {
      reply.responseConnectedGet = ResponseConnectedGet(connected: true);
    } else {
      return;
    }
    _socket.add(
      RpcMessage(
        type: MessageType.MESSAGE_TYPE_RESPONSE,
        response: reply,
      ).writeToBuffer(),
    );
  }

  @override
  Future<Response?> sendRequestFuture(Request request) async {
    if (closed) return null;
    final id = request.id = ++_nextId;
    final completer = _pending[id] = Completer<Response?>();
    try {
      _socket.add(
        RpcMessage(
          type: MessageType.MESSAGE_TYPE_REQUEST,
          request: request,
        ).writeToBuffer(),
      );
      return await completer.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      rethrow;
    } catch (error) {
      _finish(error);
      return null;
    } finally {
      _pending.remove(id);
    }
  }

  Request _modeRequest(Mode mode) =>
      Request(requestModeSet: RequestModeSet(mode: mode));

  @override
  void sendRequest(Request request) {
    if (closed || _closing != null) return;
    final target = request.hasRequestHdspXpTSet()
        ? Mode.MODE_HDSP
        : Mode.MODE_HSP;
    if (_mode != target) {
      _mode = target;
      _command(_modeRequest(target));
    }
    _command(request);
  }

  Future<void> _command(Request request) async {
    try {
      final reply = await sendRequestFuture(request);
      if (reply != null && reply.hasError()) {
        throw StateError(
          'Handy rejected ${request.whichParams().name} (${reply.error.code})',
        );
      }
    } catch (error) {
      _abort(error);
    }
  }

  // A protocol error can leave the link writable and a script playing.
  // Send Stop before dropping the bad session, without waiting for a reply.
  void _abort(Object error) {
    if (closed) return;
    if (_mode != null && _closing == null) {
      unawaited(
        sendRequestFuture(
          Request(requestStopCurrentMode: RequestStopCurrentMode()),
        ),
      );
    }
    _finish(error);
  }

  void _finish(Object? error) {
    if (closed) return;
    _done.complete(error);
    disposeRpc();
    for (final pending in _pending.values) {
      pending.complete(null);
    }
    _pending.clear();
  }

  Future<void> close({Future<void> Function(HandyLanSession)? afterStop}) =>
      _closing ??= _close(afterStop);

  Future<void> _close(Future<void> Function(HandyLanSession)? afterStop) async {
    try {
      if (!closed && _mode != null) {
        // Give Stop a bounded chance to reach a device with buffered points.
        final stop = await sendRequestFuture(
          Request(requestStopCurrentMode: RequestStopCurrentMode()),
        ).timeout(const Duration(milliseconds: 600), onTimeout: () => null);
        if (!closed && stop != null && !stop.hasError()) {
          await afterStop?.call(this);
        }
      }
    } finally {
      _finish(null);
      try {
        await _socket.close().timeout(const Duration(seconds: 1));
      } catch (_) {
        // A lost Wi-Fi link cannot complete a closing handshake.
      }
    }
  }
}
